import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/app/app.dart';
import 'package:glassledger/app/glass.dart';
import 'package:glassledger/app/state.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/repository.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_lock_fakes.dart';

void main() {
  testWidgets('the saved accent recolors surfaces and the balance palette', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = LedgerRepository(
      LedgerDatabase(NativeDatabase.memory()),
    );
    addTearDown(repository.db.close);
    await tester.runAsync(() => repository.initialize('MAD', 'dark'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appLockStorageProvider.overrideWithValue(MemoryAppLockStorage()),
          repositoryProvider.overrideWith((_) async => repository),
        ],
        child: const GlassLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    BuildContext context() => tester.element(find.text('Appearance'));
    final scaffoldColors = <Color>{};
    final panelColors = <Color>{};
    final balanceColors = <Color>{};

    void recordPalette() {
      final theme = Theme.of(context());
      scaffoldColors.add(theme.scaffoldBackgroundColor);
      panelColors.add(theme.colorScheme.surface);
      balanceColors.add(BalancePalette.of(context()).background);
    }

    recordPalette();
    for (final (old, label, expected) in [
      ('Lavender', 'Mint', Brand.mint),
      ('Mint', 'Sky blue', Brand.sky),
    ]) {
      await tester.tap(
        find.widgetWithText(DropdownButtonFormField<String>, old),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).hitTestable().last);
      await tester.pumpAndSettle();
      expect(Theme.of(context()).colorScheme.primary, expected);
      recordPalette();
    }
    expect(scaffoldColors, hasLength(3));
    expect(panelColors, hasLength(3));
    expect(balanceColors, hasLength(3));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('balance and control text stay readable across accents', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      for (final accent in [Brand.accent, Brand.mint, Brand.sky]) {
        final theme = ledgerTheme(brightness, accent: accent);
        late BalancePalette balance;
        await tester.pumpWidget(
          Theme(
            data: theme,
            child: Builder(
              builder: (context) {
                balance = BalancePalette.of(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        final scheme = theme.colorScheme;
        expect(_contrast(scheme.onPrimary, scheme.primary), greaterThan(4.5));
        for (final stop in balance.gradient) {
          final background = Color.alphaBlend(
            Colors.white.withValues(alpha: .10),
            stop,
          );
          final text = Color.alphaBlend(
            balance.foreground.withValues(alpha: .94),
            background,
          );
          expect(_contrast(text, background), greaterThan(4.5));
        }
      }
    }
  });
}

double _contrast(Color first, Color second) {
  final a = first.computeLuminance() + .05;
  final b = second.computeLuminance() + .05;
  return a > b ? a / b : b / a;
}
