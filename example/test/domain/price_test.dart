import 'package:appcraft_test_bundle_flutter_example/cart.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cart price includes both items', () {
    const prices = [3, 5];

    expect(cartTotal(prices), 8);
  });
}
