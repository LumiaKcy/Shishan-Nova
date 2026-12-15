import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/main.dart';

void main() {
  testWidgets('ShishanApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const ShishanApp());
    await tester.pump();
    expect(find.byType(ShishanApp), findsOneWidget);
  });
}
