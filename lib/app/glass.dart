import 'dart:ui';

import 'localization.dart';

export 'localization.dart' show userError;

import 'package:material_ui/material_ui.dart';

class Brand {
  static const name = String.fromEnvironment(
    'APP_NAME',
    defaultValue: 'Finora',
  );
  static const accent = Color(0xFF9B8AFF);
  static const mint = Color(0xFF80E3CF);
  static const sky = Color(0xFF94C7FF);
  static const font = 'Manrope';
}

const _lavenderLight = Color(0xFF5543C9);
const _lavenderDark = Color(0xFFCEC4FF);
const _mintLight = Color(0xFF00665B);
const _skyLight = Color(0xFF1F59A5);

Color _tint(Color base, Color accent, double amount) =>
    Color.alphaBlend(accent.withValues(alpha: amount), base);

bool _isLavender(Color primary) =>
    primary == _lavenderLight || primary == _lavenderDark;

class BalancePalette {
  const BalancePalette._(this.gradient, this.foreground, this.shadow);

  final List<Color> gradient;
  final Color foreground, shadow;
  Color get background => gradient[1];

  static BalancePalette of(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final colors = switch (scheme.primary) {
      Brand.mint => const [
        Color(0xFF235448),
        Color(0xFF153C34),
        Color(0xFF112922),
      ],
      _mintLight => const [
        Color(0xFF16473E),
        Color(0xFF075A50),
        Color(0xFF146356),
      ],
      Brand.sky => const [
        Color(0xFF224F75),
        Color(0xFF193955),
        Color(0xFF12283D),
      ],
      _skyLight => const [
        Color(0xFF173C70),
        Color(0xFF174B81),
        Color(0xFF1C5B91),
      ],
      _ =>
        dark
            ? const [Color(0xFF343342), Color(0xFF22222B), Color(0xFF1A1B22)]
            : const [Color(0xFF4235C4), Color(0xFF513DC2), Color(0xFF7B47BA)],
    };
    return BalancePalette._(
      colors,
      dark ? const Color(0xFFF8F4FF) : Colors.white,
      dark ? Colors.black : colors.first,
    );
  }
}

class GlassShape {
  static const control = 14.0;
  static const card = 23.0;
  static const frame = 32.0;
}

ThemeData ledgerTheme(
  Brightness brightness, {
  Color accent = Brand.accent,
  bool highContrast = false,
}) {
  final dark = brightness == Brightness.dark;
  final originalAccent = accent == Brand.accent;
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
      .copyWith(
        primary: switch ((dark, accent)) {
          (true, Brand.accent) => _lavenderDark,
          (true, _) => accent,
          (false, Brand.accent) => _lavenderLight,
          (false, Brand.mint) => _mintLight,
          (false, Brand.sky) => _skyLight,
          _ => _tint(accent, const Color(0xFF0C1534), .60),
        },
        onPrimary: dark ? const Color(0xFF19112B) : Colors.white,
        secondary: dark ? const Color(0xFFFFAA90) : const Color(0xFF8D4678),
        surface: originalAccent
            ? (dark ? const Color(0xFF202126) : const Color(0xFFF9F7FF))
            : dark
            ? _tint(const Color(0xFF1B2024), accent, .08)
            : _tint(const Color(0xFFFFFFFF), accent, .14),
        onSurface: dark ? const Color(0xFFF5F2FA) : const Color(0xFF201C35),
        onSurfaceVariant: dark
            ? Color(highContrast ? 0xFFECE8F2 : 0xFFADA9B7)
            : Color(highContrast ? 0xFF29243D : 0xFF5E5773),
        outline: dark ? const Color(0xFF77737E) : const Color(0xFF8B81A8),
        error: dark ? const Color(0xFFFFADAD) : const Color(0xFFA02849),
        onError: dark ? const Color(0xFF370815) : Colors.white,
      );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
    fontFamily: Brand.font,
    splashFactory: InkRipple.splashFactory,
  );
  TextStyle weight(
    TextStyle? style,
    FontWeight fontWeight, {
    double? spacing,
  }) => (style ?? const TextStyle()).copyWith(
    fontWeight: fontWeight,
    fontVariations: [FontVariation('wght', fontWeight.value.toDouble())],
    letterSpacing: spacing,
    color: scheme.onSurface,
  );
  final border = BorderRadius.circular(GlassShape.control);
  final shape = RoundedRectangleBorder(borderRadius: border);
  final fill = dark
      ? const Color(0xFF323036)
      : Colors.white.withValues(alpha: highContrast ? 1 : .54);
  return base.copyWith(
    scaffoldBackgroundColor: originalAccent
        ? (dark ? const Color(0xFF151517) : const Color(0xFFE8E5F7))
        : dark
        ? _tint(const Color(0xFF121418), accent, .08)
        : _tint(const Color(0xFFF2F4F8), accent, .27),
    canvasColor: scheme.surface,
    focusColor: scheme.primary.withValues(alpha: dark ? .32 : .23),
    dividerColor: scheme.outline.withValues(alpha: highContrast ? .65 : .21),
    textTheme: base.textTheme.copyWith(
      displaySmall: weight(
        base.textTheme.displaySmall,
        FontWeight.w800,
        spacing: -1.8,
      ),
      headlineLarge: weight(
        base.textTheme.headlineLarge,
        FontWeight.w800,
        spacing: -1.3,
      ),
      headlineSmall: weight(
        base.textTheme.headlineSmall,
        FontWeight.w800,
        spacing: -.8,
      ),
      titleLarge: weight(
        base.textTheme.titleLarge,
        FontWeight.w700,
        spacing: -.38,
      ),
      titleMedium: weight(
        base.textTheme.titleMedium,
        FontWeight.w700,
        spacing: -.12,
      ),
      titleSmall: weight(base.textTheme.titleSmall, FontWeight.w700),
      labelLarge: weight(
        base.textTheme.labelLarge,
        FontWeight.w700,
        spacing: .1,
      ),
      labelSmall: weight(
        base.textTheme.labelSmall,
        FontWeight.w700,
        spacing: .3,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: border,
        borderSide: BorderSide(color: scheme.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: border,
        borderSide: BorderSide(
          color: scheme.outline.withValues(alpha: highContrast ? .7 : .27),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: border,
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
      floatingLabelStyle: TextStyle(color: scheme.primary),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 14),
            shape: shape,
            minimumSize: const Size(44, 44),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? BorderSide(color: scheme.onPrimary, width: 2)
                  : BorderSide.none,
            ),
          ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        side: BorderSide(color: scheme.outline.withValues(alpha: .55)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        minimumSize: const Size(44, 44),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: shape, minimumSize: const Size(44, 44))
          .copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? BorderSide(color: scheme.primary, width: 2)
                  : BorderSide.none,
            ),
          ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: shape,
        minimumSize: const Size(44, 44),
      ),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: border),
      iconColor: scheme.onSurfaceVariant,
      minTileHeight: 48,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.transparent,
      elevation: 0,
      indicatorColor: scheme.primary.withValues(alpha: dark ? .22 : .13),
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 21,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GlassShape.card),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outline.withValues(alpha: .24),
      thickness: 1,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        borderRadius: BorderRadius.circular(10),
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
  const LedgerBackdrop({
    super.key,
    required this.child,
    this.mobileAtmosphere = true,
  });
  final Widget child;
  final bool mobileAtmosphere;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (GlassEffects.of(context)?.opaque == true) {
      return ColoredBox(color: theme.scaffoldBackgroundColor, child: child);
    }
    return LayoutBuilder(
      builder: (context, size) => Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _Atmosphere(
                dark: theme.brightness == Brightness.dark,
                mobile: mobileAtmosphere && size.maxWidth < 700,
                accent: theme.colorScheme.primary,
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _Atmosphere extends CustomPainter {
  const _Atmosphere({
    required this.dark,
    required this.mobile,
    required this.accent,
  });
  final bool dark, mobile;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final lavender = _isLavender(accent);
    final colors = !lavender
        ? dark
              ? [
                  _tint(const Color(0xFF171A1D), accent, mobile ? .29 : .22),
                  _tint(const Color(0xFF121417), accent, .08),
                  _tint(const Color(0xFF181B20), accent, .14),
                ]
              : [
                  _tint(Colors.white, accent, mobile ? .36 : .23),
                  _tint(const Color(0xFFF9FBFE), accent, .10),
                  _tint(const Color(0xFFF8FBFE), accent, mobile ? .43 : .27),
                ]
        : dark
        ? mobile
              ? const [Color(0xFF34297B), Color(0xFF242044), Color(0xFF171627)]
              : const [Color(0xFF26272D), Color(0xFF101115), Color(0xFF17181D)]
        : mobile
        ? const [Color(0xFFDDD8FF), Color(0xFFA39AED), Color(0xFF7870D2)]
        : const [Color(0xFFD2CCF4), Color(0xFFF3EAF3), Color(0xFFE7EAF9)];
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ).createShader(bounds),
    );

    final width = size.width;
    final height = size.height;
    final long = size.longestSide;
    void glow(double x, double y, double radius, Color hue) {
      final center = Offset(width * x, height * y);
      final glowBounds = Rect.fromCircle(center: center, radius: radius);
      canvas.drawRect(
        glowBounds,
        Paint()
          ..shader = RadialGradient(
            colors: [hue, hue.withValues(alpha: 0)],
            stops: const [.08, 1],
          ).createShader(glowBounds),
      );
    }

    glow(
      .16,
      .02,
      long * .49,
      lavender
          ? (dark ? const Color(0x275F6485) : const Color(0xA39880EC))
          : accent.withValues(alpha: dark ? .14 : .28),
    );
    glow(
      .97,
      .09,
      long * .39,
      lavender
          ? (dark ? const Color(0x268C7672) : const Color(0xA5FFE4E9))
          : Colors.white.withValues(alpha: dark ? .05 : .33),
    );
    glow(
      .51,
      .95,
      long * .42,
      dark ? const Color(0x2B060509) : const Color(0x9CFDF9FF),
    );
    if (mobile) {
      for (final (x, y, diameter, tint) in [
        (
          .89,
          .18,
          .33,
          lavender
              ? const Color(0xA2E3DAFF)
              : Colors.white.withValues(alpha: .35),
        ),
        (
          .02,
          .58,
          .49,
          lavender ? const Color(0x90634BC3) : accent.withValues(alpha: .25),
        ),
        (
          .97,
          .76,
          .38,
          lavender ? const Color(0x805E49BD) : accent.withValues(alpha: .18),
        ),
      ]) {
        final orb = Rect.fromCircle(
          center: Offset(width * x, height * y),
          radius: width * diameter / 2,
        );
        canvas.drawCircle(
          orb.center,
          orb.width / 2,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [tint, tint.withValues(alpha: .07)],
            ).createShader(orb),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Atmosphere oldDelegate) =>
      oldDelegate.dark != dark ||
      oldDelegate.mobile != mobile ||
      oldDelegate.accent != accent;
}

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.blur = false,
    this.emphasis = false,
    this.frame = false,
  });
  final Widget child;
  final EdgeInsets padding;
  final bool blur, emphasis, frame;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final opaque = GlassEffects.of(context)?.opaque == true;
    final radius = BorderRadius.circular(
      frame ? GlassShape.frame : GlassShape.card,
    );
    final surface = frame
        ? _isLavender(scheme.primary)
              ? (dark ? const Color(0xFF141519) : const Color(0xFFF7F2FE))
              : _tint(scheme.surface, scheme.primary, dark ? .04 : .10)
        : scheme.surface;
    final compact = MediaQuery.sizeOf(context).width < 700;
    final opacity = frame ? (dark ? .87 : .48) : (dark ? .94 : .72);
    final tint = surface.withValues(
      alpha: compact && !dark && !frame ? .73 : opacity,
    );
    final content = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: opaque ? surface : null,
        gradient: opaque
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: const [0, .48, 1],
                colors: [
                  Color.alphaBlend(
                    Colors.white.withValues(
                      alpha: dark
                          ? (emphasis ? .085 : .047)
                          : (emphasis ? .45 : .32),
                    ),
                    tint,
                  ),
                  tint,
                  Color.alphaBlend(
                    scheme.primary.withValues(alpha: dark ? .02 : .042),
                    tint,
                  ),
                ],
              ),
        border: Border.all(
          color: opaque
              ? scheme.outline.withValues(alpha: .83)
              : Colors.white.withValues(
                  alpha: dark ? (frame ? .17 : .11) : (frame ? .91 : .76),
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
          if (!opaque)
            BoxShadow(
              color: (dark ? Colors.black : const Color(0xFF51446E)).withValues(
                alpha: frame ? (dark ? .36 : .16) : (dark ? .17 : .075),
              ),
              blurRadius: frame ? 43 : 25,
              spreadRadius: frame ? -7 : -5,
              offset: Offset(0, frame ? 13 : 7),
            ),
        ],
      ),
      child: blur && !opaque
          ? ClipRRect(
              borderRadius: radius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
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
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final (light, dark, ink) = switch (primary) {
      Brand.mint || _mintLight => (
        const Color(0xFFCBF6E9),
        const Color(0xFF76D5BF),
        const Color(0xFF0E3A31),
      ),
      Brand.sky || _skyLight => (
        const Color(0xFFD3ECFF),
        const Color(0xFF91BCFB),
        const Color(0xFF142E55),
      ),
      _ => (
        const Color(0xFFDAD0FF),
        const Color(0xFFA491FA),
        const Color(0xFF24194F),
      ),
    };
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .25),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [light, dark],
          ),
        ),
        child: CustomPaint(painter: _RisingMark(ink)),
      ),
    );
  }
}

class _RisingMark extends CustomPainter {
  const _RisingMark(this.ink);

  final Color ink;

  // Coordinates match the Finora launcher artwork on the 108-unit grid.
  static final _shape = Path()
    ..addPolygon(const [
      Offset(29, 75),
      Offset(29, 46),
      Offset(51, 28),
      Offset(74, 28),
      Offset(79, 33),
      Offset(79, 40),
      Offset(56, 40),
      Offset(42, 52),
      Offset(42, 55),
      Offset(68, 55),
      Offset(68, 68),
      Offset(42, 68),
      Offset(42, 79),
      Offset(33, 79),
    ], true);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 108, size.height / 108);
    canvas.drawPath(_shape, Paint()..color = ink);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RisingMark oldDelegate) => oldDelegate.ink != ink;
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
  String action, {
  bool destructive = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(dialog.tr('Cancel', 'إلغاء')),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(dialog).colorScheme.error,
                    foregroundColor: Theme.of(dialog).colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
