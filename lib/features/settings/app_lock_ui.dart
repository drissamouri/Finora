import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/forms.dart';
import '../../app/glass.dart';
import '../../app/state.dart';
import '../../core/app_lock.dart';

class AppLockScreen extends StatelessWidget {
  const AppLockScreen({super.key, required this.controller});

  final AppLockController controller;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => switch (controller.phase) {
                AppLockPhase.locked when controller.isForeground =>
                  _PinUnlockForm(controller: controller),
                AppLockPhase.locked => const EmptyPanel(
                  icon: Icons.lock_outline,
                  title: '${Brand.name} is locked',
                  detail: 'Return to the app to unlock your ledger.',
                ),
                AppLockPhase.unavailable => EmptyPanel(
                  icon: Icons.lock_outline,
                  title: 'Unable to access PIN settings',
                  detail:
                      'Check that this device can access its secure storage.',
                  action: FilledButton(
                    onPressed: controller.initialize,
                    child: const Text('Try again'),
                  ),
                ),
                _ => const CircularProgressIndicator(),
              },
            ),
          ),
        ),
      ),
    ),
  );
}

class _PinUnlockForm extends StatefulWidget {
  const _PinUnlockForm({required this.controller});

  final AppLockController controller;

  @override
  State<_PinUnlockForm> createState() => _PinUnlockFormState();
}

class _PinUnlockFormState extends State<_PinUnlockForm> {
  final _pin = TextEditingController();
  Timer? _countdown;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    _countdown?.cancel();
    if (widget.controller.retryAfter == Duration.zero) return;
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        if (widget.controller.retryAfter == Duration.zero) {
          timer.cancel();
          _error = null;
        }
      });
    });
  }

  Future<void> _unlock() async {
    if (_busy || widget.controller.retryAfter > Duration.zero) return;
    final pin = _pin.text;
    _pin.clear();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.unlock(pin);
    } on AppLockException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
      _startCountdown();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wait = widget.controller.retryAfter;
    final waiting = wait > Duration.zero;
    final seconds = (wait.inMilliseconds / 1000).ceil();
    final hint = waiting
        ? 'Too many attempts. Try again in $seconds ${seconds == 1 ? 'second' : 'seconds'}.'
        : _error;
    return GlassPanel(
      emphasis: true,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(alignment: Alignment.centerLeft, child: BrandMark()),
          const SizedBox(height: 16),
          Text(
            '${Brand.name} is locked',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          _PinField(
            label: 'App PIN',
            controller: _pin,
            enabled: !_busy && !waiting,
            autofocus: true,
            onSubmitted: (_) => _unlock(),
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(
                liveRegion: !waiting,
                child: Text(hint, style: TextStyle(color: negative(context))),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy || waiting ? null : _unlock,
            child: _busy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Unlock'),
          ),
        ],
      ),
    );
  }
}

class AppLockSettings extends ConsumerWidget {
  const AppLockSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lock = ref.watch(appLockProvider);
    return ListenableBuilder(
      listenable: lock,
      builder: (context, _) {
        final enabled = lock.phase == AppLockPhase.unlocked;
        void edit(_PinAction action) => showEditor<bool>(
          context,
          _PinEditor(controller: lock, action: action),
        );

        return GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('App lock', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                enabled
                    ? 'The app locks when you leave it or after inactivity.'
                    : 'Require a PIN when you open or return to the app.',
              ),
              const SizedBox(height: 12),
              if (enabled) ...[
                ChoiceField(
                  label: 'Lock after inactivity',
                  value: lock.timeoutMinutes.toString(),
                  options: AppLockController.timeoutOptions.map(
                    (minutes, label) => MapEntry(minutes.toString(), label),
                  ),
                  onChanged: (value) async {
                    if (value == null) return;
                    try {
                      await lock.setTimeout(int.parse(value));
                    } on AppLockException catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(error.message)));
                      }
                    }
                  },
                ),
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (enabled) ...[
                    FilledButton.icon(
                      onPressed: lock.lock,
                      icon: const Icon(Icons.lock_outline),
                      label: const Text('Lock now'),
                    ),
                    OutlinedButton(
                      onPressed: () => edit(_PinAction.change),
                      child: const Text('Change PIN'),
                    ),
                    TextButton(
                      onPressed: () => edit(_PinAction.disable),
                      child: const Text('Turn off app lock'),
                    ),
                  ] else
                    FilledButton.icon(
                      onPressed: () => edit(_PinAction.enable),
                      icon: const Icon(Icons.lock_outline),
                      label: const Text('Set up PIN'),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

enum _PinAction {
  enable('Set up PIN', 'Enable app lock'),
  change('Change PIN', 'Save new PIN'),
  disable('Turn off app lock', 'Turn off');

  const _PinAction(this.title, this.label);

  final String title, label;
}

class _PinEditor extends StatefulWidget {
  const _PinEditor({required this.controller, required this.action});

  final AppLockController controller;
  final _PinAction action;

  @override
  State<_PinEditor> createState() => _PinEditorState();
}

class _PinEditorState extends State<_PinEditor> {
  final _current = TextEditingController();
  final _newPin = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onSessionChange);
  }

  void _onSessionChange() {
    final controller = widget.controller;
    if (!controller.isForeground ||
        controller.phase == AppLockPhase.locked ||
        controller.phase == AppLockPhase.unavailable) {
      _clearFields();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onSessionChange);
    _current.dispose();
    _newPin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _clearFields() {
    _current.clear();
    _newPin.clear();
    _confirm.clear();
  }

  Future<void> _save() async {
    final current = _current.text;
    final pin = _newPin.text;
    if (widget.action != _PinAction.disable && pin != _confirm.text) {
      throw const FormatException('The new PINs do not match.');
    }
    _clearFields();
    try {
      await switch (widget.action) {
        _PinAction.enable => widget.controller.enable(pin),
        _PinAction.change => widget.controller.changePin(current, pin),
        _PinAction.disable => widget.controller.disable(current),
      };
    } on AppLockException catch (error) {
      throw FormatException(error.message);
    }
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: widget.action.title,
    action: widget.action.label,
    fields: [
      if (widget.action != _PinAction.enable)
        _PinField(label: 'Current PIN', controller: _current, autofocus: true),
      if (widget.action != _PinAction.disable) ...[
        const Text(AppLockController.pinHint),
        if (widget.action == _PinAction.enable)
          const Text('Keep your PIN somewhere safe. It cannot be recovered.'),
        _PinField(
          label: 'New PIN',
          controller: _newPin,
          autofocus: widget.action == _PinAction.enable,
        ),
        _PinField(label: 'Confirm new PIN', controller: _confirm),
      ],
    ],
    onSave: _save,
  );
}

class _PinField extends StatelessWidget {
  const _PinField({
    required this.label,
    required this.controller,
    this.autofocus = false,
    this.enabled = true,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final bool autofocus, enabled;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    enabled: enabled,
    autofocus: autofocus,
    obscureText: true,
    autocorrect: false,
    enableSuggestions: false,
    enableInteractiveSelection: false,
    autofillHints: const [],
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(12),
    ],
    onSubmitted: onSubmitted,
    decoration: InputDecoration(labelText: label),
  );
}
