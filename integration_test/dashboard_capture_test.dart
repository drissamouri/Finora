import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../test/support/dashboard_capture.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('FINORA_CAPTURE');
  const designatedDirectory = String.fromEnvironment('FINORA_VISUAL_OUTPUT');
  for (final theme in Platform.isAndroid ? ['light'] : ['light', 'dark']) {
    testWidgets('Capture the native $theme dashboard', skip: !enabled, (
      tester,
    ) async {
      final directory = designatedDirectory.isEmpty
          ? path.join((await getApplicationSupportDirectory()).path, 'visuals')
          : designatedDirectory;
      final platform = Platform.isAndroid ? 'android' : 'windows';
      await renderDashboard(
        tester,
        theme: theme,
        capture: File(path.join(directory, 'finora-$platform-$theme.png')),
      );
    });
  }
}
