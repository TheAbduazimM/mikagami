import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sync_notes/data/services/image_storage_service.dart';

void main() {
  group('ImageStorageService', () {
    test('extracts and removes mikagami-img references cleanly', () {
      const text = '''
Привет
![image](mikagami-img://abc-123.png)
Середина
![photo](mikagami-img://def-456.jpg)
![image](mikagami-img://abc-123.png)
''';

      final refs = ImageStorageService.extractImageFileNames(text);
      expect(refs, ['abc-123.png', 'def-456.jpg']);

      final cleaned = ImageStorageService.removeImageReference(
        text,
        'abc-123.png',
      );
      expect(cleaned, isNot(contains('abc-123.png')));
      expect(cleaned, contains('def-456.jpg'));
      expect(cleaned, contains('Привет'));
    });

    test('saves and resolves local image bytes offline', () async {
      final tempDir = await Directory.systemTemp.createTemp('mikagami_img_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final storage = ImageStorageService(customDirectory: tempDir);
      final fakePngBytes = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);

      final snippet = await storage.saveImageBytes(
        fakePngBytes,
        extension: 'png',
      );
      expect(snippet, startsWith('![image](mikagami-img://'));
      expect(snippet, endsWith('.png)'));

      final fileNames = ImageStorageService.extractImageFileNames(snippet);
      expect(fileNames.length, 1);

      final resolved = await storage.resolveImageFile(fileNames.first);
      expect(resolved, isNotNull);
      expect(await resolved!.readAsBytes(), fakePngBytes);
    });
  });
}
