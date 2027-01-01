import 'package:campus_event_registration_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'signed-out users see the catalogue sign-in screen without Firebase',
    (tester) async {
      var attempts = 0;
      await tester.pumpWidget(
        MainApp(
          sessions: Stream<String?>.value(null),
          signIn: (email, password) async {
            attempts++;
            throw StateError('Offline');
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Campus Events'), findsOneWidget);
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      expect(attempts, 0);
      expect(find.text('Enter your email and password.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField).first,
        'student@example.com',
      );
      await tester.enterText(find.byType(TextField).last, 'fixture');
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(attempts, 1);
      expect(find.textContaining('Could not sign in'), findsOneWidget);
    },
  );
}
