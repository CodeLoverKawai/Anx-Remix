import 'package:anx_reader/utils/platform_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AnxPlatform', () {
    test('defines explicit AnxPlatformEnum.web value', () {
      expect(AnxPlatformEnum.values, contains(AnxPlatformEnum.web));
    });

    test('reports non-web on Dart VM', () {
      expect(AnxPlatform.isWeb, isFalse);
      expect(AnxPlatform.type, isNot(AnxPlatformEnum.web));
    });
  });
}
