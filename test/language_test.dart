import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/app/app.dart';
import 'package:glassledger/app/language_field.dart';
import 'package:glassledger/app/state.dart';
import 'package:glassledger/core/app_lock.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/money.dart';
import 'package:glassledger/core/repository.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_lock_fakes.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<void> chooseLanguage(WidgetTester tester, String option) async {
    final selector = find.descendant(
      of: find.byType(LanguageField),
      matching: find.byType(DropdownButtonFormField<String>),
    );
    await tester.ensureVisible(selector);
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  testWidgets('welcome language is restored and can be changed in settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = LedgerRepository(
      LedgerDatabase(NativeDatabase.memory()),
    );
    addTearDown(repository.db.close);
    Widget app() => ProviderScope(
      overrides: [
        appLockStorageProvider.overrideWithValue(MemoryAppLockStorage()),
        repositoryProvider.overrideWith((ref) async => repository),
      ],
      child: const GlassLedgerApp(),
    );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Welcome to Finora'), findsOneWidget);
    await chooseLanguage(tester, 'العربية');
    final welcome = find.text('مرحبًا بك في Finora');
    expect(welcome, findsOneWidget);
    expect(Directionality.of(tester.element(welcome)), TextDirection.rtl);
    expect(
      MaterialLocalizations.of(tester.element(welcome)).cancelButtonLabel,
      'الإلغاء',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(welcome, findsOneWidget);

    final start = find.text('فتح Finora');
    await tester.ensureVisible(start);
    await tester.tap(start);
    await tester.pumpAndSettle();
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('التحليلات'));
    await tester.pumpAndSettle();
    expect(find.text('التدفق النقدي'), findsOneWidget);
    expect(find.text('الادخار المتوقع'), findsNothing);
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    await chooseLanguage(tester, 'English');
    expect(find.text('Appearance'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('Appearance'))),
      TextDirection.ltr,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('the PIN screen uses Arabic before it opens financial data', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final storage = MemoryAppLockStorage();
    final setup = AppLockController(storage, derivePin: testPinDeriver);
    await setup.initialize();
    await setup.enable('122436');
    setup.dispose();
    final repository = LedgerRepository(
      LedgerDatabase(NativeDatabase.memory()),
    );
    addTearDown(repository.db.close);
    var opened = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appLockProvider.overrideWith((ref) {
            final controller = AppLockController(
              storage,
              derivePin: testPinDeriver,
            );
            ref.onDispose(controller.dispose);
            return controller;
          }),
          repositoryProvider.overrideWith((ref) async {
            opened = true;
            return repository;
          }),
        ],
        child: const GlassLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(opened, isFalse);
    await chooseLanguage(tester, 'العربية');
    expect(find.text('Finora مقفل'), findsOneWidget);
    expect(opened, isFalse);

    await tester.enterText(
      find.widgetWithText(TextField, 'رمز قفل التطبيق'),
      '١٢٢٤٣٦',
    );
    await tester.tap(find.text('فتح القفل'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(find.text('مرحبًا بك في Finora'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  test('Arabic-Indic amounts retain the same minor-unit precision', () {
    expect(parseMinor('١٬٢٣٤٫٥٦', 'MAD'), 123456);
    expect(parseMinor('−۱۲۳٫۴۵', 'MAD'), -12345);
    expect(() => parseMinor('١٬٢', 'MAD'), throwsFormatException);
    expect(() => parseMinor('١٫٢٣٤', 'MAD'), throwsFormatException);
  });
}
