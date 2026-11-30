import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'glass.dart';
import 'localization.dart';

bool get usesWindowsCaption =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

class WindowsFrame extends StatelessWidget {
  const WindowsFrame({super.key, required this.child, this.search});

  final Widget child;
  final VoidCallback? search;

  @override
  Widget build(BuildContext context) {
    if (!usesWindowsCaption) return child;
    return Overlay.wrap(
      child: LedgerBackdrop(
        mobileAtmosphere: false,
        child: Column(
          children: [
            _WindowsCaption(search: search),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _WindowsCaption extends StatefulWidget {
  const _WindowsCaption({this.search});
  final VoidCallback? search;

  @override
  State<_WindowsCaption> createState() => _WindowsCaptionState();
}

class _WindowsCaptionState extends State<_WindowsCaption> {
  static const _commands = MethodChannel('finora/windows_caption');
  static final StreamController<MethodCall> _events =
      StreamController.broadcast(
        onListen: () => _commands.setMethodCallHandler((call) async {
          _events.add(call);
        }),
        onCancel: () => _commands.setMethodCallHandler(null),
      );
  late final StreamSubscription<MethodCall> _subscription;
  bool _maximized = false, _maximizeHovered = false;

  @override
  void initState() {
    super.initState();
    _subscription = _events.stream.listen((call) {
      if (!mounted) return;
      switch (call.method) {
        case 'maximized':
          setState(() => _maximized = call.arguments == true);
        case 'maximizeHovered':
          setState(() => _maximizeHovered = call.arguments == true);
      }
    });
    _readState();
  }

  Future<void> _readState() async {
    try {
      final value = await _commands.invokeMethod<bool>('isMaximized');
      if (mounted) setState(() => _maximized = value ?? false);
    } on MissingPluginException {
      // Flutter widget tests have no native window.
    }
  }

  Future<void> _send(String command) async {
    try {
      await _commands.invokeMethod<void>(command);
    } on MissingPluginException {
      // Flutter widget tests have no native window.
    }
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Keep these caption dimensions in sync with the Win32 hit testing.
    return SizedBox(
      height: 46,
      child: Padding(
        padding: const EdgeInsets.only(left: 14, right: 10),
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            const BrandMark(size: 22),
            const SizedBox(width: 8),
            SizedBox(
              width: 84,
              child: Text(
                Brand.name,
                style: theme.textTheme.titleSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (widget.search != null)
              SizedBox(
                width: 200,
                height: 32,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: theme.colorScheme.surface.withValues(
                      alpha: .58,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 13),
                    side: BorderSide(
                      color: theme.colorScheme.outline.withValues(alpha: .25),
                    ),
                    alignment: Alignment.centerLeft,
                  ),
                  onPressed: widget.search,
                  icon: const Icon(Icons.search_rounded, size: 16),
                  label: Text(
                    context.tr('Search Finora', 'البحث في Finora'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            const Spacer(),
            _button(context.tr('Minimize', 'تصغير'), Icons.remove, 'minimize'),
            _button(
              _maximized
                  ? context.tr('Restore window', 'استعادة النافذة')
                  : context.tr('Maximize', 'تكبير'),
              _maximized ? Icons.filter_none_rounded : Icons.crop_square,
              'toggleMaximize',
              hovered: _maximizeHovered,
            ),
            _button(
              context.tr('Close', 'إغلاق'),
              Icons.close_rounded,
              'close',
              close: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _button(
    String label,
    IconData icon,
    String command, {
    bool close = false,
    bool hovered = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final overlay = close ? colors.error : colors.primary;
    return SizedBox(
      width: 46,
      height: 34,
      child: Material(
        color: hovered ? overlay.withValues(alpha: .16) : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: IconButton(
          onPressed: () => _send(command),
          tooltip: label,
          padding: EdgeInsets.zero,
          icon: Icon(icon, size: 17),
          style: ButtonStyle(
            overlayColor: WidgetStatePropertyAll(
              overlay.withValues(alpha: close ? .20 : .13),
            ),
          ),
        ),
      ),
    );
  }
}
