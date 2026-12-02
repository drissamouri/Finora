import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'platform_storage.dart';
import 'secure_database.dart'
    show finoraStorageDirectory, usesLegacyStorageIdentity;

const _disabledRecord = '{"version":1,"enabled":false}';
const _defaultTimeout = 5;
const _maximumFailedAttempts = 9;
const _storageError = AppLockException(
  'Finora could not access its PIN settings. Try again.',
);

abstract interface class AppLockStorage {
  Future<String?> read();
  Future<void> write(String value);
}

class SecureAppLockStorage implements AppLockStorage {
  const SecureAppLockStorage();

  static String get _key => usesLegacyStorageIdentity
      ? 'glassledger.appLock.v1'
      : 'finora.appLock.v1';

  Future<File> _marker() async {
    final directory = await getApplicationSupportDirectory();
    return File(
      path.join(directory.path, finoraStorageDirectory, 'app-pin.enrolled'),
    );
  }

  @override
  Future<String?> read() async {
    final value = await finoraStorage.read(key: _key);
    final marker = await _marker();
    // The marker contains no credentials. It distinguishes lost secure settings
    // from an installation that has never enabled a PIN.
    if (value == null && await marker.exists()) throw _storageError;
    if (value != null && value != _disabledRecord) {
      await marker.create(recursive: true);
    }
    return value;
  }

  @override
  Future<void> write(String value) async {
    final marker = await _marker();
    await finoraStorage.write(key: _key, value: value);
    if (value != _disabledRecord) {
      await marker.create(recursive: true);
    }
  }
}

enum AppLockPhase { checking, disabled, locked, unlocked, unavailable }

class AppLockException implements Exception {
  const AppLockException(this.message);

  final String message;
}

typedef PinDeriver = Future<List<int>> Function(String pin, List<int> salt);

class AppLockController extends ChangeNotifier {
  AppLockController(
    this._storage, {
    PinDeriver derivePin = _derivePin,
    this._now = DateTime.now,
  }) : _derive = derivePin;

  static const timeoutOptions = {
    1: '1 minute',
    5: '5 minutes',
    15: '15 minutes',
  };
  static const pinHint = 'Use 6 to 12 digits.';

  final AppLockStorage _storage;
  final PinDeriver _derive;
  final DateTime Function() _now;
  AppLockPhase _phase = AppLockPhase.checking;
  _PinRecord? _record;
  _PinRecord? _pendingFailure;
  Timer? _idleTimer;
  bool _busy = false;
  bool _foreground = true;
  bool _disposed = false;
  int _session = 0;

  AppLockPhase get phase => _phase;
  bool get isForeground => _foreground;
  int get timeoutMinutes => _record?.timeoutMinutes ?? _defaultTimeout;

  Duration get retryAfter {
    final until = _record?.retryUntil;
    if (until == null) return Duration.zero;
    final remaining = until.difference(_now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  Future<void> initialize() async {
    if (_busy ||
        (_phase != AppLockPhase.checking &&
            _phase != AppLockPhase.unavailable)) {
      return;
    }
    _busy = true;
    _setPhase(AppLockPhase.checking);
    try {
      final value = await _storage.read();
      _record = value == null || value == _disabledRecord
          ? null
          : _PinRecord.decode(value);
      final pending = _pendingFailure;
      final current = _record;
      if (pending != null &&
          current != null &&
          Hash(pending.verifier) == Hash(current.verifier)) {
        await _save(pending);
      }
      _pendingFailure = null;
      _setPhase(_record == null ? AppLockPhase.disabled : AppLockPhase.locked);
    } catch (_) {
      _setPhase(AppLockPhase.unavailable);
    } finally {
      _busy = false;
    }
  }

  Future<void> enable(String pin) =>
      _run(AppLockPhase.disabled, (session) async {
        final record = await _newRecord(pin, _defaultTimeout);
        _requireSession(session);
        await _save(record);
        _setPhase(
          _foreground && session == _session
              ? AppLockPhase.unlocked
              : AppLockPhase.locked,
        );
        registerActivity();
      });

  Future<void> unlock(String pin) => _run(AppLockPhase.locked, (session) async {
    final current = _record!;
    await _verify(pin, current);
    _requireSession(session);
    if (current.failedAttempts != 0) await _save(current.withAttemptState(0));
    _requireSession(session);
    _setPhase(AppLockPhase.unlocked);
    registerActivity();
  });

  Future<void> changePin(String currentPin, String newPin) =>
      _run(AppLockPhase.unlocked, (session) async {
        _validatePin(newPin);
        await _verify(currentPin, _record!);
        final replacement = await _newRecord(newPin, timeoutMinutes);
        _requireSession(session);
        await _save(replacement);
        registerActivity();
      });

  Future<void> disable(String currentPin) =>
      _run(AppLockPhase.unlocked, (session) async {
        await _verify(currentPin, _record!);
        _requireSession(session);
        await _save(null);
        _setPhase(AppLockPhase.disabled);
      });

  Future<void> setTimeout(int minutes) =>
      _run(AppLockPhase.unlocked, (_) async {
        if (!timeoutOptions.containsKey(minutes)) {
          throw const AppLockException('Choose an available lock timeout.');
        }
        await _save(_record!.withTimeout(minutes));
        registerActivity();
        if (!_disposed) notifyListeners();
      });

  void registerActivity() {
    if (_disposed || _phase != AppLockPhase.unlocked || !_foreground) return;
    _idleTimer?.cancel();
    _idleTimer = Timer(Duration(minutes: timeoutMinutes), lock);
  }

  void setForeground(bool foreground) {
    if (_disposed || _foreground == foreground) return;
    final phase = _phase;
    _foreground = foreground;
    if (!foreground) lock();
    if (phase == AppLockPhase.locked || phase == AppLockPhase.disabled) {
      notifyListeners();
    }
  }

  void lock() {
    _session++;
    if (_phase == AppLockPhase.unlocked) _setPhase(AppLockPhase.locked);
  }

  Future<void> _run(
    AppLockPhase expected,
    Future<void> Function(int session) operation,
  ) async {
    if (_busy || _disposed || !_foreground || _phase != expected) {
      throw const AppLockException(
        'This PIN action is unavailable. Try again.',
      );
    }
    _busy = true;
    try {
      await operation(_session);
    } on AppLockException {
      rethrow;
    } catch (_) {
      _setPhase(AppLockPhase.unavailable);
      throw _storageError;
    } finally {
      _busy = false;
    }
  }

  void _requireSession(int session) {
    if (_disposed || !_foreground || session != _session) {
      throw const AppLockException('The session was locked. Try again.');
    }
  }

  Future<void> _verify(String pin, _PinRecord current) async {
    if (retryAfter > Duration.zero) {
      throw const AppLockException('Too many attempts. Wait and try again.');
    }
    _validatePin(pin);
    final actual = await _derive(pin, current.salt);
    if (Hash(actual) == Hash(current.verifier)) return;

    final failures = min(current.failedAttempts + 1, _maximumFailedAttempts);
    final delay = failures < 5 ? null : min(30 << (failures - 5), 300);
    final until = delay == null ? null : _now().add(Duration(seconds: delay));
    final updated = current.withAttemptState(failures, until);
    _pendingFailure = updated;
    await _save(updated);
    _pendingFailure = null;
    throw AppLockException(
      delay == null
          ? 'The PIN is incorrect.'
          : 'Too many attempts. Wait and try again.',
    );
  }

  static void _validatePin(String pin) {
    if (!RegExp(r'^[0-9]{6,12}$').hasMatch(pin)) {
      throw const AppLockException(pinHint);
    }
  }

  Future<_PinRecord> _newRecord(String pin, int timeout) async {
    _validatePin(pin);
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    return _PinRecord(salt, await _derive(pin, salt), timeout, 0, null);
  }

  Future<void> _save(_PinRecord? record) async {
    try {
      await _storage.write(record?.encode() ?? _disabledRecord);
      _record = record;
    } catch (_) {
      _setPhase(AppLockPhase.unavailable);
      throw _storageError;
    }
  }

  void _setPhase(AppLockPhase next) {
    if (_disposed || _phase == next) return;
    _phase = next;
    if (next != AppLockPhase.unlocked) {
      _idleTimer?.cancel();
      _idleTimer = null;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _idleTimer?.cancel();
    super.dispose();
  }
}

Future<List<int>> _derivePin(String pin, List<int> salt) =>
    Isolate.run(() async {
      final input = SecretKeyData(
        ascii.encode(pin),
        overwriteWhenDestroyed: true,
      );
      try {
        // Parameters are fixed by the version of the stored verifier.
        final key = await Argon2id(
          parallelism: 1,
          memory: 19 * 1024,
          iterations: 2,
          hashLength: 32,
        ).deriveKey(secretKey: input, nonce: salt);
        return await key.extractBytes();
      } finally {
        input.destroy();
      }
    });

class _PinRecord {
  const _PinRecord(
    this.salt,
    this.verifier,
    this.timeoutMinutes,
    this.failedAttempts,
    this.retryUntil,
  );

  final List<int> salt, verifier;
  final int timeoutMinutes, failedAttempts;
  final DateTime? retryUntil;

  factory _PinRecord.decode(String value) {
    final record = jsonDecode(value);
    if (record is! Map<String, dynamic> ||
        record['version'] != 1 ||
        record['enabled'] != true) {
      throw const FormatException('Invalid PIN settings.');
    }
    final salt = base64Decode(record['salt'] as String);
    final verifier = base64Decode(record['verifier'] as String);
    final timeout = record['timeoutMinutes'] as int;
    final attempts = record['failedAttempts'] as int;
    final retry = record['retryUntil'] as int?;
    if (salt.length != 16 ||
        verifier.length != 32 ||
        !AppLockController.timeoutOptions.containsKey(timeout) ||
        attempts < 0 ||
        attempts > _maximumFailedAttempts ||
        (attempts >= 5) != (retry != null)) {
      throw const FormatException('Invalid PIN settings.');
    }
    return _PinRecord(
      salt,
      verifier,
      timeout,
      attempts,
      retry == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(retry, isUtc: true),
    );
  }

  _PinRecord withTimeout(int timeout) =>
      _PinRecord(salt, verifier, timeout, failedAttempts, retryUntil);

  _PinRecord withAttemptState(int attempts, [DateTime? until]) =>
      _PinRecord(salt, verifier, timeoutMinutes, attempts, until);

  String encode() => jsonEncode({
    'version': 1,
    'enabled': true,
    'salt': base64Encode(salt),
    'verifier': base64Encode(verifier),
    'timeoutMinutes': timeoutMinutes,
    'failedAttempts': failedAttempts,
    'retryUntil': retryUntil?.millisecondsSinceEpoch,
  });
}
