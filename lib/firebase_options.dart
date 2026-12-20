// Android options are copied from this project's google-services.json.
// Web and iOS values remain placeholders; configure those platforms by
// running, from the project root:
//
//   dart pub global activate flutterfire_cli
//   flutterfire configure
//
// That command registers selected platforms and generates their options.
// See README.md -> "Firebase setup" for the full walkthrough.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;


class DefaultFirebaseOptions {
  static FirebaseOptions? get currentPlatformOrNull {
    if (kIsWeb) {
      return hasValidConfig(web) ? web : null;
    }

    switch (Platform.operatingSystem) {
      case 'android':
        return hasValidConfig(android) ? android : null;
      case 'ios':
        return hasValidConfig(ios) ? ios : null;
      default:
        return null;
    }
  }

  static FirebaseOptions get currentPlatform {
    final options = currentPlatformOrNull;
    if (options != null) {
      return options;
    }

    throw UnsupportedError(
      'DefaultFirebaseOptions have not been configured for this platform. '
      'Run `flutterfire configure` to generate real values.',
    );
  }

  static bool hasValidConfig(FirebaseOptions options) {
    return options.apiKey != 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE' &&
        options.appId != 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE' &&
        options.messagingSenderId != 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE' &&
        options.projectId != 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE';
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE',
    appId: 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE',
    messagingSenderId: 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE',
    projectId: 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE',
    authDomain: 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE',
    storageBucket: 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyB_4KS4l85SijyjzBbObbxa-tNctiEmyfQ',
    appId: '1:725445269016:android:8f318278c7be080a6e156d',
    messagingSenderId: '725445269016',
    projectId: 'calmwatch-capstone',
    storageBucket: 'calmwatch-capstone.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE',
    appId: 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE',
    messagingSenderId: 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE',
    projectId: 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE',
    storageBucket: 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE',
    iosBundleId: 'com.example.calmwatchApp',
  );
  
}
