import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final title = Zone.current[#catalogTitle] as String;
  testWidgets('catalog shows the title', (tester) async {
    await tester.pumpWidget(Text(title, textDirection: TextDirection.ltr));

    expect(find.text('Catalog'), findsOneWidget);
  });
}
