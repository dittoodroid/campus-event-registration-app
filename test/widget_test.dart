import 'package:campus_event_registration_app/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the starter opens without Firebase credentials', (tester) async {
    await tester.pumpWidget(const MainApp());
    expect(find.text('Campus Events'), findsOneWidget);
  });
}
