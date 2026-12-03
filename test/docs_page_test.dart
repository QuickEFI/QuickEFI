import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/docs/docs_page.dart';

void main() {
  testWidgets('使用文档从内置资源加载指南', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: DocsPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('指南总览'), findsWidgets);
    expect(find.textContaining('QuickEFI'), findsWidgets);
  });
}
