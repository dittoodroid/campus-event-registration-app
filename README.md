# campus-event-registration-app
BIIT 3302 Campus Event Registration App (Flutter + Firebase) — Section 3, Group fooney

## Run the starter

Use Flutter stable (tested with 3.50.4 and Dart 3.14.4). Open the repository root in VS Code and run these commands in the terminal.

    flutter pub get
    flutter run -d chrome

For Android, install the Android SDK and start an emulator or connect a phone. Run `flutter devices` and then `flutter run -d DEVICE_ID`, replacing DEVICE_ID with the listed ID. iOS requires macOS and Xcode.

The starter displays Campus Events. Firebase Core, Authentication and Cloud Firestore are installed. The starter does not connect to a backend yet. Keep Firebase configuration, credentials and signing keys out of Git.

## Team workflow

Once the starter is merged, switch to main, pull the latest changes and create one branch per feature (for example, `git switch -c feature/auth`). Put screens in lib/screens, data models in lib/models and Firebase access in lib/services. Run `flutter analyze` and `flutter test` before requesting review.
