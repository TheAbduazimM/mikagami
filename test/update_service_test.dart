import 'package:flutter_test/flutter_test.dart';
import 'package:sync_notes/data/services/update_service.dart';

void main() {
  group('UpdateService', () {
    test('compares semantic versions accurately', () {
      expect(UpdateService.isNewerVersion('1.0.1', '1.0.0'), isTrue);
      expect(UpdateService.isNewerVersion('v1.0.10', '1.0.9'), isTrue);
      expect(UpdateService.isNewerVersion('v2.0.0', '1.9.9'), isTrue);
      expect(UpdateService.isNewerVersion('1.1.0+5', '1.0.9+99'), isTrue);

      expect(UpdateService.isNewerVersion('1.0.1', '1.0.1'), isFalse);
      expect(UpdateService.isNewerVersion('1.0.0', '1.0.1'), isFalse);
      expect(UpdateService.isNewerVersion('v0.9.9', '1.0.0'), isFalse);
    });

    test('picks platform-specific installer asset for Windows and Android', () {
      final sampleRelease = <String, dynamic>{
        'tag_name': 'v1.2.0',
        'name': 'Mikagami v1.2.0',
        'body': 'Исправлены ошибки и добавлены улучшения.',
        'html_url': 'https://github.com/TheAbduazimM/mikagami/releases/tag/v1.2.0',
        'assets': [
          {
            'name': 'Mikagami-Setup.exe',
            'browser_download_url':
                'https://github.com/TheAbduazimM/mikagami/releases/download/v1.2.0/Mikagami-Setup.exe',
          },
          {
            'name': 'Mikagami-Android.apk',
            'browser_download_url':
                'https://github.com/TheAbduazimM/mikagami/releases/download/v1.2.0/Mikagami-Android.apk',
          },
          {
            'name': 'SHA256SUMS.txt',
            'browser_download_url':
                'https://github.com/TheAbduazimM/mikagami/releases/download/v1.2.0/SHA256SUMS.txt',
          },
        ],
      };

      final winUpdate = UpdateService.parseReleaseJson(
        sampleRelease,
        currentVersion: '1.0.1',
        platform: UpdatePlatform.windows,
      );
      expect(winUpdate, isNotNull);
      expect(winUpdate!.latestVersion, '1.2.0');
      expect(winUpdate.downloadUrl, endsWith('Mikagami-Setup.exe'));

      final androidUpdate = UpdateService.parseReleaseJson(
        sampleRelease,
        currentVersion: '1.0.1',
        platform: UpdatePlatform.android,
      );
      expect(androidUpdate, isNotNull);
      expect(androidUpdate!.downloadUrl, endsWith('Mikagami-Android.apk'));

      final alreadyLatest = UpdateService.parseReleaseJson(
        sampleRelease,
        currentVersion: '1.2.0',
        platform: UpdatePlatform.windows,
      );
      expect(alreadyLatest, isNull);
    });
  });
}
