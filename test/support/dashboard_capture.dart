import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finora/app/app.dart';
import 'package:finora/app/state.dart';
import 'package:finora/core/database.dart';
import 'package:finora/core/repository.dart';

import 'app_lock_fakes.dart';
import 'dashboard_fixture.dart';

Future<void> renderDashboard(
  WidgetTester tester, {
  required String theme,
  File? capture,
  Future<void> Function()? beforeCapture,
}) async {
  final repository = LedgerRepository(LedgerDatabase(NativeDatabase.memory()));
  addTearDown(repository.db.close);
  await tester.runAsync(() => seedDashboard(repository, theme));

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
        child: const FinoraApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text('Net worth'), findsOneWidget);
  expect(find.text('Left this month'), findsOneWidget);
  expect(find.text('38,850.00 MAD'), findsOneWidget);
  expect(find.text('29,390.00 MAD'), findsOneWidget);
  expect(find.text('8,400.00 MAD'), findsOneWidget);
  expect(find.text('1,060.00 MAD'), findsOneWidget);
  expect(find.text('Spending by category'), findsOneWidget);
  expect(find.text('Potential savings'), findsOneWidget);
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
