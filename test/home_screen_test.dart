import 'package:campus_event_registration_app/screens/home_screen.dart';
import 'package:campus_event_registration_app/services/event_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('bottom tabs switch between the three screens', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          eventService: EventService(readDocuments: () async => {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No events available.'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.bookmark_outline));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'My Registrations'), findsOneWidget);
    expect(find.text('No events available.'), findsNothing);

    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Profile'), findsOneWidget);
  });
}
