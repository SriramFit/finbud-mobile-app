import 'package:finbud/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

UpdateInfo candidate({
  String versionName = '1.1.0',
  int versionCode = 2,
  int? minVersionCode,
}) => UpdateInfo(
  versionName: versionName,
  versionCode: versionCode,
  apkUrl: 'https://example.com/finbud.apk',
  minVersionCode: minVersionCode,
);

void main() {
  group('compareVersions', () {
    test('compares numerically, not lexicographically', () {
      expect(UpdateService.compareVersions('1.10.0', '1.9.9'), greaterThan(0));
      expect(UpdateService.compareVersions('1.0.0', '1.0.0'), 0);
      expect(UpdateService.compareVersions('2.0', '1.9.9.9'), greaterThan(0));
      expect(UpdateService.compareVersions('1.0', '1.0.1'), lessThan(0));
    });
  });

  group('isNewer', () {
    test('higher build number wins', () {
      expect(
        UpdateService.isNewer(
          installedVersionCode: 1,
          installedVersionName: '1.0.0',
          candidate: candidate(),
        ),
        isTrue,
      );
      expect(
        UpdateService.isNewer(
          installedVersionCode: 2,
          installedVersionName: '1.1.0',
          candidate: candidate(),
        ),
        isFalse,
      );
      expect(
        UpdateService.isNewer(
          installedVersionCode: 3,
          installedVersionName: '1.2.0',
          candidate: candidate(),
        ),
        isFalse,
      );
    });

    test('same build number falls back to version name', () {
      expect(
        UpdateService.isNewer(
          installedVersionCode: 2,
          installedVersionName: '1.0.9',
          candidate: candidate(versionName: '1.1.0', versionCode: 2),
        ),
        isTrue,
      );
    });

    test('min_version_code forces updates for older builds only', () {
      final forced = candidate(minVersionCode: 2);
      expect(forced.isForceFor(1), isTrue);
      expect(forced.isForceFor(2), isFalse);
      expect(candidate().isForceFor(1), isFalse);
    });
  });

  group('UpdateInfo.fromJson', () {
    test('parses the documented snake_case manifest', () {
      final info = UpdateInfo.fromJson({
        'version_name': '1.2.0',
        'version_code': 3,
        'apk_url': 'https://example.com/finbud-1.2.0.apk',
        'release_notes': 'Bug fixes.',
        'min_version_code': 3,
      });
      expect(info.versionName, '1.2.0');
      expect(info.versionCode, 3);
      expect(info.apkUrl, 'https://example.com/finbud-1.2.0.apk');
      expect(info.releaseNotes, 'Bug fixes.');
      expect(info.minVersionCode, 3);
    });

    test('tolerates camelCase keys and string numbers', () {
      final info = UpdateInfo.fromJson({
        'versionName': '2.0.0',
        'versionCode': '4',
        'apkUrl': 'https://example.com/a.apk',
      });
      expect(info.versionCode, 4);
      expect(info.releaseNotes, isNull);
      expect(info.minVersionCode, isNull);
    });
  });

  test('check is disabled without a manifest URL', () async {
    // No --dart-define in tests: must return null without any network use.
    expect(UpdateService.isEnabled, isFalse);
    expect(await UpdateService().checkForUpdate(), isNull);
  });
}
