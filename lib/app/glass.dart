import 'dart:ui';

import 'package:material_ui/material_ui.dart';

class Brand {
  static const name = String.fromEnvironment(
    'APP_NAME',
    defaultValue: 'GlassLedger',
  );
  static const accent = Color(0xFFB4ADFF);
  static const mark = Icons.layers_rounded;
}

ThemeData ledgerTheme(
  Brightness brightness, {
  Color accent = Brand.accent,
  bool highContrast = false,
}) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
      .copyWith(
        primary: dark
            ? accent
            : Color.alphaBlend(const Color(0x770F1045), accent),
        surface: dark ? const Color(0xFF171C32) : const Color(0xFFF8F8FF),
        onSurface: dark ? const Color(0xFFF5F7FF) : const Color(0xFF172039),
        onSurfaceVariant: dark
            ? Color(highContrast ? 0xFFE1E5F7 : 0xFFAEB8D3)
            : Color(highContrast ? 0xFF283052 : 0xFF4F5D79),
        outline: dark ? const Color(0xFF7F88AB) : const Color(0xFF687897),
      );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
  );
  return base.copyWith(
    scaffoldBackgroundColor: dark
        ? const Color(0xFF0B1020)
        : const Color(0xFFF0F2FA),
    textTheme: base.textTheme.copyWith(
      displaySmall: TextStyle(
        fontWeight: FontWeight.w700,
        letterSpacing: -1.8,
        color: scheme.onSurface,
      ),
      headlineLarge: TextStyle(
        fontWeight: FontWeight.w700,
        letterSpacing: -1.2,
        color: scheme.onSurface,
      ),
      titleLarge: TextStyle(
        fontWeight: FontWeight.w600,
        letterSpacing: -.4,
        color: scheme.onSurface,
      ),
      titleMedium: TextStyle(
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface.withValues(alpha: .7),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: scheme.outline.withValues(alpha: .4)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: TextStyle(color: scheme.onInverseSurface),
    ),
  );
}

class GlassEffects extends InheritedWidget {
  const GlassEffects({
    super.key,
    required this.opaque,
    required this.reducedMotion,
    required super.child,
  });
  final bool opaque, reducedMotion;
  static GlassEffects? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassEffects>();
  @override
  bool updateShouldNotify(GlassEffects oldWidget) =>
      opaque != oldWidget.opaque || reducedMotion != oldWidget.reducedMotion;
}

Duration motion(BuildContext context, [int milliseconds = 220]) =>
    MediaQuery.disableAnimationsOf(context) ||
        GlassEffects.of(context)?.reducedMotion == true
    ? Duration.zero
    : Duration(milliseconds: milliseconds);

Color positive(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF78E3BB)
    : const Color(0xFF087153);
Color negative(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFFA4AA)
    : const Color(0xFFA12A48);

class LedgerBackdrop extends StatelessWidget {
  const LedgerBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        gradient: GlassEffects.of(context)?.opaque == true
            ? null
            : RadialGradient(
                center: const Alignment(.74, -.88),
                radius: 1.10,
                colors: dark
                    ? const [
                        Color(0xFF242747),
                        Color(0xFF12182D),
                        Color(0xFF0B1020),
                      ]
                    : const [
                        Color(0xFFE3DFFF),
                        Color(0xFFF1F1FC),
                        Color(0xFFEDF1FA),
                      ],
                stops: const [0, .57, 1],
              ),
      ),
      child: child,
    );
  }
}

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.blur = false,
    this.emphasis = false,
  });
  final Widget child;
  final EdgeInsets padding;
  final bool blur, emphasis;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final plain = GlassEffects.of(context)?.opaque == true;
    final radius = BorderRadius.circular(23);
    final surface = emphasis
        ? Color.alphaBlend(
            scheme.primary.withValues(alpha: .12),
            scheme.surface,
          )
        : scheme.surface;
    final content = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: surface.withValues(alpha: plain ? 1 : .77),
        gradient: plain
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  scheme.primary.withValues(alpha: emphasis ? .13 : .065),
                  Colors.transparent,
                ],
              ),
        border: Border.all(
          color: scheme.outline.withValues(
            alpha: plain
                ? .8
                : emphasis
                ? .46
                : .22,
          ),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        child: Padding(padding: padding, child: child),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          if (!plain)
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .16 : .05),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
        ],
      ),
      child: blur && !plain
          ? ClipRRect(
              borderRadius: radius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: content,
              ),
            )
          : content,
    );
  }
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * .31),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFD5CCFF), Color(0xFF8B83ED)],
      ),
    ),
    child: Icon(Brand.mark, color: const Color(0xFF191637), size: size * .56),
  );
}

class EmptyPanel extends StatelessWidget {
  const EmptyPanel({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    this.action,
  });
  final IconData icon;
  final String title, detail;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassPanel(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: theme.colorScheme.primary, size: 32),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 7),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, dimensions) {
      final padding = dimensions.maxWidth >= 650 ? 28.0 : 16.0;
      return ListView(
        padding: EdgeInsets.fromLTRB(padding, 8, padding, 24),
        children: [
          for (final child in children)
            Padding(padding: const EdgeInsets.only(bottom: 16), child: child),
        ],
      );
    },
  );
}

Future<bool> confirmAction(
  BuildContext context,
  String title,
  String detail,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

String userError(Object error) => switch (error) {
  FormatException(:final message) => message,
  ArgumentError(:final message) =>
    message?.toString() ?? 'Some values need attention.',
  _ => 'GlassLedger could not save the change. Try again.',
};
