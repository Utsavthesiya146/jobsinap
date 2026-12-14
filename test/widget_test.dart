import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobsinap/src/widgets/offline_view.dart';

void main() {
  testWidgets('OfflineView renders retry button and triggers callback',
      (WidgetTester tester) async {
    var retried = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OfflineView(
            onRetry: () {
              retried = true;
            },
          ),
        ),
      ),
    );

    expect(find.text('Connection Unavailable'), findsOneWidget);
    expect(find.text('Retry Connection'), findsOneWidget);

    await tester.tap(find.text('Retry Connection'));
    await tester.pump();

    expect(retried, isTrue);
  });
}
