// Generated from the Firebase staging apps. Keep production options separate.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

abstract final class StagingFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'RentFlow staging Firebase options are not configured for web.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        {
          return android;
        }
      case TargetPlatform.iOS:
        {
          return ios;
        }
      default:
        throw UnsupportedError(
          'RentFlow staging Firebase options support iOS and Android only.',
        );
    }
  }

  static const android = FirebaseOptions(
    apiKey: "AIzaSyAuhuRQqo8TytYX7vMFywSXxgqTpDUX9T8",
    appId: "1:187979351403:android:0a66ae70dcb762a352782e",
    messagingSenderId: "187979351403",
    projectId: "rentflow-staging-2026",
    storageBucket: "rentflow-staging-2026.firebasestorage.app",
  );

  static const ios = FirebaseOptions(
    apiKey: "AIzaSyAuhuRQqo8TytYX7vMFywSXxgqTpDUX9T8",
    appId: "1:187979351403:ios:38dbc50d5189352752782e",
    messagingSenderId: "187979351403",
    projectId: "rentflow-staging-2026",
    storageBucket: "rentflow-staging-2026.firebasestorage.app",
    iosBundleId: 'com.rentflow.app',
  );
}
