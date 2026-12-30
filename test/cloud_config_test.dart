import 'package:flutter_test/flutter_test.dart';

import 'package:finbud/cloud/cloud_config.dart';

void main() {
  group('CloudConfig', () {
    test('accepts a normal Supabase project URL', () {
      expect(
        CloudConfig.validate(
          url: 'https://abcd.supabase.co',
          key: 'sb_publishable_1234567890abcdef',
        ),
        isNull,
      );
    });

    test('rejects a URL without a scheme', () {
      expect(
        CloudConfig.validateUrl('abcd.supabase.co'),
        contains('full project URL'),
      );
    });

    test('rejects a short key', () {
      expect(CloudConfig.validateKey('abc'), contains('too short'));
    });

    test('normalizes trailing slashes', () {
      const config = CloudConfig(
        url: 'https://abcd.supabase.co/',
        key: 'sb_publishable_1234567890abcdef',
      );
      expect(config.normalizedUrl, 'https://abcd.supabase.co');
      expect(config.host, 'abcd.supabase.co');
    });

    test('memory store round-trips a config', () async {
      final store = MemoryCloudConfigStore();
      expect(await store.read(), isNull);

      await store.write(
        const CloudConfig(
          url: 'https://abcd.supabase.co',
          key: 'sb_publishable_1234567890abcdef',
        ),
      );
      final loaded = await store.read();
      expect(loaded?.url, 'https://abcd.supabase.co');
      expect(loaded?.key, 'sb_publishable_1234567890abcdef');

      await store.clear();
      expect(await store.read(), isNull);
    });
  });
}
