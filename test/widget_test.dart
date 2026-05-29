import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_policy_app/app.dart';

void main() {
  testWidgets('Smoke test app launch', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(
      const ProviderScope(
        child: BrokerPolicyApp(),
      ),
    );

    // Basic assertion ensuring the app boots
    expect(find.byType(BrokerPolicyApp), findsOneWidget);
  });
}
