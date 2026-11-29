import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../test/support/dashboard_capture.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('FINORA_CAPTURE');
  const designatedDirectory = String.fromEnvironment('FINORA_VISUAL_OUTPUT');
  final cases = Platform.isAndroid
      ? [('android-light', 'light', null)]
      : [
          ('windows-restored', 'light', [920, 650]),
          ('windows-maximized', 'light', [920, 650]),
          ('windows-small', 'light', [650, 550]),
          ('windows-dark', 'dark', [920, 650]),
        ];
  for (final (name, theme, size) in cases) {
    testWidgets('Capture the native $name dashboard', skip: !enabled, (
      tester,
    ) async {
      final directory = designatedDirectory.isEmpty
          ? path.join((await getApplicationSupportDirectory()).path, 'visuals')
          : designatedDirectory;
      await renderDashboard(
        tester,
        theme: theme,
        capture: File(path.join(directory, 'finora-$name.png')),
        beforeCapture: size == null
            ? null
            : () => _prepareWindow(tester, name, size),
      );
    });
  }
}

const _caption = MethodChannel('finora/windows_caption');

Future<void> _prepareWindow(
  WidgetTester tester,
  String name,
  List<int> size,
) async {
  await _caption.invokeMethod<void>('resizeForCapture', size);
  await tester.pumpAndSettle();
  expect(await _caption.invokeMethod<bool>('hasExtendedClient'), isTrue);
  expect(find.byTooltip('Minimize'), findsOneWidget);
  expect(find.byTooltip('Close'), findsOneWidget);

  if (name == 'windows-maximized') {
    await tester.tap(find.byTooltip('Maximize'));
    await tester.pumpAndSettle();
    expect(await _caption.invokeMethod<bool>('isMaximized'), isTrue);
    expect(find.byTooltip('Restore window'), findsOneWidget);
  } else if (name == 'windows-restored') {
    await tester.tap(find.byTooltip('Maximize'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Restore window'));
    await tester.pumpAndSettle();
    expect(await _caption.invokeMethod<bool>('isMaximized'), isFalse);
    await tester.tap(find.byTooltip('Minimize'));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(await _caption.invokeMethod<bool>('isMinimized'), isTrue);
    await _caption.invokeMethod<void>('resizeForCapture', size);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search Finora'));
    await tester.pumpAndSettle();
    expect(
      find.text('Find a section, account, goal, or transaction'),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
  }
}
