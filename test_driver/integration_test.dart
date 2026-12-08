import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  await integrationDriver(
    onScreenshot: (String screenshotName, List<int> screenshotBytes, [Map<String, Object?>? args]) async {
      final dir = Directory('/Users/hiteshprajapati/.gemini/antigravity/brain/93f5007f-384f-4291-8484-ad3b347dc2db/scratch/phase8b_evidence');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final file = File('${dir.path}/$screenshotName.png');
      await file.writeAsBytes(screenshotBytes);
      return true;
    },
  );
}
