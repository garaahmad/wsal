import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wsal/smart_features/smart_features_app.dart';

void main() {
  testWidgets('AccessBridgeSmartFeaturesApp renders Smart Modules hub', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: AccessBridgeSmartFeaturesApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AccessBridge Smart Modules'), findsOneWidget);
    expect(find.text('Offline Field Forms'), findsOneWidget);
    expect(find.text('AI Complaint Formatter'), findsOneWidget);
    expect(find.text('OCR Document Import'), findsOneWidget);
  });
}
