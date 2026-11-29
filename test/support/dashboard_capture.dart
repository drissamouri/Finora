import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glassledger/app/app.dart';
import 'package:glassledger/app/state.dart';
import 'package:glassledger/core/database.dart';
import 'package:glassledger/core/ledger.dart';
import 'package:glassledger/core/repository.dart';

import 'app_lock_fakes.dart';

Future<void> renderDashboard(
  WidgetTester tester, {
  required String theme,
  File? capture,
  Future<void> Function()? beforeCapture,
}) async {
  final repository = LedgerRepository(LedgerDatabase(NativeDatabase.memory()));
  addTearDown(repository.db.close);
  await tester.runAsync(() async {
    await repository.initialize(
      'MAD',
      theme,
      account: 'Checking',
      opening: 425000,
    );
    final cash = (await repository.read()).accounts.single.id;
    final today = DateTime.now();
    for (var month = -3; month <= 0; month++) {
      final date = DateTime(today.year, today.month + month, 1);
      for (final (category, title, kind, amount) in [
        ('Income', 'Salary', EntryKind.income, 1260000 + month.abs() * 87000),
        ('Housing', 'Rent', EntryKind.expense, 385000 + month.abs() * 32000),
        ('Groceries', 'Weekly groceries', EntryKind.expense, 148000),
        ('Transport', 'Transit pass', EntryKind.expense, 82400),
        ('Utilities', 'Electricity', EntryKind.expense, 98600),
      ]) {
        await repository.saveEntry(
          Entry(
            id: '$month-$category',
            accountId: cash,
            kind: kind,
            minor: amount,
            date: date,
            title: title,
            category: category,
          ),
        );
      }
    }
  });

  final boundaryKey = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundaryKey,
      child: ProviderScope(
        key: ObjectKey(repository),
        overrides: [
          appLockStorageProvider.overrideWithValue(MemoryAppLockStorage()),
          repositoryProvider.overrideWith((ref) async => repository),
        ],
        child: const GlassLedgerApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text('Net worth'), findsOneWidget);
  expect(find.text('Left this month'), findsOneWidget);
  expect(find.text('Spending by category'), findsOneWidget);
  expect(tester.takeException(), isNull);
  await beforeCapture?.call();
  if (capture != null) {
    await tester.runAsync(() async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      final image = await boundary.toImage();
      try {
        final png = await image.toByteData(format: ImageByteFormat.png);
        await capture.parent.create(recursive: true);
        await capture.writeAsBytes(
          png!.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    });
    expect(capture.existsSync(), isTrue);
  }
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}
