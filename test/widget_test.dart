import 'package:flutter_test/flutter_test.dart';

import 'package:digital_darsi_app/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const DigitalDarsiApp());
    await tester.pumpAndSettle();

    // Verify the app launches successfully
    expect(find.byType(DigitalDarsiApp), findsOneWidget);
  });
}
