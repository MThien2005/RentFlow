import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';

abstract final class FirebaseEnvironment {
  static const useEmulators = bool.fromEnvironment('FIREBASE_EMULATORS');
  static const _host = String.fromEnvironment(
    'FIREBASE_EMULATOR_HOST',
    defaultValue: '127.0.0.1',
  );
  static const region = 'us-central1';
  static late final FirebaseApp app;

  static Future<void> initialize() async {
    if (useEmulators && kReleaseMode) {
      throw StateError('Firebase Emulator không được phép trong bản release.');
    }
    if (useEmulators) {
      app = await Firebase.initializeApp(
        name: 'rentflow-demo',
        options: FirebaseOptions(
          apiKey: 'demo-api-key',
          appId: defaultTargetPlatform == TargetPlatform.android
              ? '1:1234567890:android:0123456789abcdef'
              : '1:1234567890:ios:0123456789abcdef',
          messagingSenderId: '1234567890',
          projectId: 'demo-rentflow',
        ),
      );
      await FirebaseAuth.instanceFor(app: app).useAuthEmulator(_host, 9099);
      FirebaseFirestore.instanceFor(app: app).useFirestoreEmulator(_host, 8089);
    } else {
      app = await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  }
}
