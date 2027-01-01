import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import '../../firebase_options_staging.dart';

abstract final class FirebaseEnvironment {
  static const productionApiUrl =
      'https://rentflow-backend-production.vercel.app';
  static const stagingApiHost = 'rentflow-backend-staging.vercel.app';
  static const _productionRuntime =
      !useEmulators && environment == 'production';

  /// Selects the Firebase project at build/run time. With no defines,
  /// Production is selected; Emulator mode takes precedence when enabled.
  static const environment = String.fromEnvironment(
    'FIREBASE_ENV',
    defaultValue: 'production',
  );
  static const useEmulators = bool.fromEnvironment('FIREBASE_EMULATORS');

  /// Production defaults to the migrated summary-backed billing path. Staging
  /// and Emulator remain opt-in and can be overridden with dart-define.
  static const useContractBillingSummaries = bool.fromEnvironment(
    'CONTRACT_BILLING_SUMMARIES',
    defaultValue: _productionRuntime,
  );

  /// Staging and Emulator have no implicit Backend URL. This avoids an
  /// accidental call to Production when those environments are selected.
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: _productionRuntime ? productionApiUrl : '',
  );

  /// Production defaults to the Hybrid API. Staging and Emulator can opt in
  /// explicitly; API failures never fall back to direct Firestore writes.
  static const useHybridBillingApi = bool.fromEnvironment(
    'HYBRID_BILLING_API',
    defaultValue: _productionRuntime,
  );
  static const _host = String.fromEnvironment(
    'FIREBASE_EMULATOR_HOST',
    defaultValue: '127.0.0.1',
  );
  static const _authEmulatorPort = int.fromEnvironment(
    'FIREBASE_AUTH_EMULATOR_PORT',
    defaultValue: 9099,
  );
  static const _firestoreEmulatorPort = int.fromEnvironment(
    'FIRESTORE_EMULATOR_PORT',
    defaultValue: 8089,
  );
  static const region = 'us-central1';
  static FirebaseApp? _app;
  static FirebaseApp get app =>
      _app ?? (throw StateError('Firebase chưa được khởi tạo.'));

  static bool get isInitialized => _app != null;

  static String get expectedProjectId => switch (environment) {
    _ when useEmulators => 'demo-rentflow',
    'staging' => 'rentflow-staging-2026',
    'production' => 'rentflow-2026',
    _ => throw StateError('FIREBASE_ENV phải là staging hoặc production.'),
  };

  static String? get appName => switch (environment) {
    _ when useEmulators => 'rentflow-demo',
    'staging' => 'rentflow-staging',
    'production' => null,
    _ => throw StateError('FIREBASE_ENV phải là staging hoặc production.'),
  };

  /// Restricts Staging and Emulator Backend hosts even when an explicit
  /// dart-define is supplied. Production may use its deployed API default.
  static void validateBackendRouting() {
    final apiUri = Uri.tryParse(apiBaseUrl);
    if (apiBaseUrl.isNotEmpty &&
        (apiUri == null || !apiUri.hasScheme || apiUri.host.isEmpty)) {
      throw StateError('API_BASE_URL phải là URL hợp lệ.');
    }
    if (apiBaseUrl.isEmpty) return;
    final host = apiUri?.host;
    const localHosts = {'localhost', '127.0.0.1', '10.0.2.2'};
    if (useEmulators && host != null && !localHosts.contains(host)) {
      throw StateError('Firebase Emulator chỉ được gọi Backend local.');
    }
    if (environment == 'staging' &&
        host != null &&
        host != stagingApiHost &&
        !localHosts.contains(host)) {
      throw StateError(
        'Staging chỉ được gọi Backend Staging hoặc Backend local.',
      );
    }
  }

  static Future<void> initialize() async {
    if (_app != null) return;
    validateBackendRouting();
    if (useEmulators && kReleaseMode) {
      throw StateError('Firebase Emulator không được phép trong bản release.');
    }
    if (useEmulators) {
      final emulatorOptions = FirebaseOptions(
        apiKey: 'demo-api-key',
        appId: defaultTargetPlatform == TargetPlatform.android
            ? '1:1234567890:android:0123456789abcdef'
            : '1:1234567890:ios:0123456789abcdef',
        messagingSenderId: '1234567890',
        projectId: 'demo-rentflow',
      );
      _app = await _initializeOrGet(name: appName, options: emulatorOptions);
      await FirebaseAuth.instanceFor(
        app: app,
      ).useAuthEmulator(_host, _authEmulatorPort);
      FirebaseFirestore.instanceFor(
        app: app,
      ).useFirestoreEmulator(_host, _firestoreEmulatorPort);
    } else {
      final options = switch (environment) {
        'staging' => StagingFirebaseOptions.currentPlatform,
        'production' => DefaultFirebaseOptions.currentPlatform,
        _ => throw StateError('FIREBASE_ENV phải là staging hoặc production.'),
      };
      // A named Staging app prevents a native/default Firebase app or a
      // previously persisted Production session from being reused on device.
      _app = await _initializeOrGet(name: appName, options: options);
    }
    if (_app!.options.projectId != expectedProjectId) {
      throw StateError(
        'Firebase project không khớp môi trường $environment: '
        'dự kiến $expectedProjectId, nhận ${_app!.options.projectId}.',
      );
    }
  }

  static Future<FirebaseApp> _initializeOrGet({
    String? name,
    required FirebaseOptions options,
  }) async {
    final existing = Firebase.apps.where(
      (app) => app.name == (name ?? '[DEFAULT]'),
    );
    if (existing.isNotEmpty) {
      final app = existing.first;
      if (app.options.projectId != options.projectId) {
        throw StateError(
          'Firebase app ${name ?? '[DEFAULT]'} đang trỏ đến project khác.',
        );
      }
      return app;
    }
    try {
      return await Firebase.initializeApp(name: name, options: options);
    } on FirebaseException catch (error) {
      if (error.code != 'duplicate-app') rethrow;
      final app = Firebase.app(name ?? '[DEFAULT]');
      if (app.options.projectId != options.projectId) {
        throw StateError(
          'Firebase app ${name ?? '[DEFAULT]'} đang trỏ đến project khác.',
        );
      }
      return app;
    }
  }
}
