import 'dart:io';

import 'package:flutter/rendering.dart' show debugDisableShadows;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

import 'support/dashboard_capture.dart';

void main() {
  setUpAll(() async {
    await (FontLoader(
      'Manrope',
    )..addFont(rootBundle.load('assets/fonts/Manrope.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  for (final (name, size, theme) in [
    ('windows-light', const Size(1440, 900), 'light'),
    ('windows-dark', const Size(1440, 900), 'dark'),
    ('windows-restored', const Size(1024, 736), 'light'),
    ('windows-narrow', const Size(880, 535), 'light'),
    ('android', const Size(412, 892), 'light'),
    ('compact-phone', const Size(320, 568), 'dark'),
  ]) {
    testWidgets(
      '$name fits the dashboard',
      variant: TargetPlatformVariant({
        name.startsWith('windows')
            ? TargetPlatform.windows
            : TargetPlatform.android,
      }),
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final directory = Platform.environment['FINORA_CAPTURE_DIR'];
        final oldShadowSetting = debugDisableShadows;
        if (directory != null) debugDisableShadows = false;
        try {
          await renderDashboard(
            tester,
            theme: theme,
            capture: directory == null
                ? null
                : File(path.join(directory, 'finora-$name.png')),
            beforeCapture: name.startsWith('windows')
                ? () async {
                    expect(find.byTooltip('Minimize'), findsOneWidget);
                    expect(find.byTooltip('Close'), findsOneWidget);
                  }
                : null,
          );
        } finally {
          debugDisableShadows = oldShadowSetting;
        }
      },
    );
  }
}
