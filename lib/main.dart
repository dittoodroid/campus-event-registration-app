import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'screens/event_list_screen.dart';
import 'screens/catalogue_sign_in.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final auth = FirebaseAuth.instance;
  runApp(
    MainApp(
      sessions: auth.authStateChanges().map((user) => user?.uid),
      signIn: (email, password) async {
        await auth.signInWithEmailAndPassword(email: email, password: password);
      },
    ),
  );
}

class MainApp extends StatelessWidget {
  const MainApp({super.key, required this.sessions, required this.signIn});

  final Stream<String?> sessions;
  final Future<void> Function(String, String) signIn;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<String?>(
      stream: sessions,
      builder: (context, snapshot) {
        final Widget home;
        if (snapshot.hasError) {
          home = const Scaffold(
            body: Center(
              child: Text(
                'Unable to check your session. Please reopen the app.',
              ),
            ),
          );
        } else if (snapshot.connectionState == ConnectionState.waiting) {
          home = const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        } else if (snapshot.hasData) {
          home = const EventListScreen();
        } else {
          home = CatalogueSignIn(signIn: signIn);
        }
        return MaterialApp(
          // Clear the navigation stack when the signed-in account changes.
          key: ValueKey(snapshot.data),
          debugShowCheckedModeBanner: false,
          title: 'Campus Events',
          theme: ThemeData(colorSchemeSeed: const Color(0xFF00695C)),
          home: home,
        );
      },
    );
  }
}
