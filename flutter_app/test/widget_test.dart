import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/src/focilo_app.dart';
import 'package:flutter_app/src/focilo_store.dart';

void main() {
  testWidgets('renders Focilo mobile shell', (WidgetTester tester) async {
    await tester.pumpWidget(
      FociloApp(storeFactory: FociloStore.createInMemory),
    );
    await tester.pumpAndSettle();

    expect(find.text('Focilo'), findsWidgets);
    expect(find.text('Board'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });
}
