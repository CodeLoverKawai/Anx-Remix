import 'package:anx_reader/utils/webView/gererate_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('resolveFoliateIndexUrl', () {
    test('uses local shelf server URL on native platforms', () {
      expect(
        resolveFoliateIndexUrl(isWeb: false, serverPort: 8765),
        'http://127.0.0.1:8765/foliate-js/index.html',
      );
    });

    test('uses default assets:// URL on Web when no env override is set', () {
      expect(
        resolveFoliateIndexUrl(isWeb: true, serverPort: 8765, envFoliateUrl: ''),
        'assets://./foliate/index.html',
      );
    });

    test('uses ANX_FOLIATE_URL override on Web when provided', () {
      expect(
        resolveFoliateIndexUrl(
          isWeb: true,
          serverPort: 8765,
          envFoliateUrl: '  assets/assets/foliate-js/index.html  ',
        ),
        'assets/assets/foliate-js/index.html',
      );
    });
  });
}
