# campus-event-registration-app
BIIT 3302 Campus Event Registration App (Flutter + Firebase) — Section 3, Group fooney

## Run the starter

Use Flutter stable (tested with 3.50.4 and Dart 3.14.4). Open the repository root in VS Code and run these commands in the terminal.

    flutter pub get
    flutter run -d chrome

For Android, install the Android SDK and start an emulator or connect a phone. Run `flutter devices` and then `flutter run -d DEVICE_ID`, replacing DEVICE_ID with the listed ID. iOS requires macOS and Xcode.

The app currently has a temporary sign-in screen, the event list and event details.

**Start here: [docs/TASKS.md](docs/TASKS.md)** shows who does what and by when.

## Firebase setup (needed once)

`lib/firebase_options.dart` and `google-services.json` are not in Git, so the app will not build on a fresh clone until you generate them. Ask for access to the `fooney` Firebase project, then run:

    npm install -g firebase-tools
    firebase login
    dart pub global activate flutterfire_cli
    flutterfire configure --project=fooney --platforms=android,web

Do not commit the generated files, credentials or signing keys.

## Team workflow

1. `git switch main && git pull`
2. Create your branch, for example `git switch -c feature/registration`.
3. Put screens in `lib/screens`, data models in `lib/models` and Firebase access in `lib/services`.
4. Run `flutter analyze` and `flutter test`.
5. Push and open a pull request. Merge into `main` after review.
