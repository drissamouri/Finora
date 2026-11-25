import 'package:glassledger/core/app_lock.dart';

class MemoryAppLockStorage implements AppLockStorage {
  String? value;
  bool readFails = false;
  bool writeFails = false;

  @override
  Future<String?> read() async {
    if (readFails) throw StateError('Test read failed');
    return value;
  }

  @override
  Future<void> write(String value) async {
    if (writeFails) throw StateError('Test write failed');
    this.value = value;
  }
}

Future<List<int>> testPinDeriver(String pin, List<int> salt) async =>
    List.generate(32, (i) => pin.codeUnitAt(i % pin.length) ^ salt[i % 16]);
