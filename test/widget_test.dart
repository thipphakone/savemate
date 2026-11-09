import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:savemate/app.dart';

void main() {
  testWidgets('SaveMate app renders successfully', (WidgetTester tester) async {
    // Build the application.
    await tester.pumpWidget(const ProviderScope(child: SaveMateApp()));

    await tester.pumpAndSettle();

    // Verify that the application is rendered.
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
