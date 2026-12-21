import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('locale uses the language and country codes', () {
    const locale = Locale('en', 'GB');

    expect(locale.toLanguageTag(), 'en-GB');
  });
}
