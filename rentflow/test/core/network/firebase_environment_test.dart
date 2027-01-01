import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/core/network/firebase_environment.dart';

void main() {
  test(
    'Firebase environment maps the selected project and isolates Staging',
    () {
      final productionRuntime =
          !FirebaseEnvironment.useEmulators &&
          FirebaseEnvironment.environment == 'production';
      const configuredApiUrl = String.fromEnvironment('API_BASE_URL');
      final expectedApiUrl = configuredApiUrl.isNotEmpty
          ? configuredApiUrl
          : productionRuntime
          ? FirebaseEnvironment.productionApiUrl
          : '';
      final expectedSummaryMode = productionRuntime
          ? const bool.fromEnvironment(
              'CONTRACT_BILLING_SUMMARIES',
              defaultValue: true,
            )
          : const bool.fromEnvironment(
              'CONTRACT_BILLING_SUMMARIES',
              defaultValue: false,
            );
      final expectedHybridApi = productionRuntime
          ? const bool.fromEnvironment('HYBRID_BILLING_API', defaultValue: true)
          : const bool.fromEnvironment(
              'HYBRID_BILLING_API',
              defaultValue: false,
            );
      if (FirebaseEnvironment.useEmulators) {
        expect(FirebaseEnvironment.expectedProjectId, 'demo-rentflow');
        expect(FirebaseEnvironment.appName, 'rentflow-demo');
      } else if (FirebaseEnvironment.environment == 'staging') {
        expect(FirebaseEnvironment.expectedProjectId, 'rentflow-staging-2026');
        expect(FirebaseEnvironment.appName, 'rentflow-staging');
      } else {
        expect(FirebaseEnvironment.environment, 'production');
        expect(FirebaseEnvironment.expectedProjectId, 'rentflow-2026');
        expect(FirebaseEnvironment.appName, isNull);
      }
      expect(
        FirebaseEnvironment.useContractBillingSummaries,
        expectedSummaryMode,
      );
      expect(FirebaseEnvironment.useHybridBillingApi, expectedHybridApi);
      expect(FirebaseEnvironment.apiBaseUrl, expectedApiUrl);
    },
  );

  test('non-Production environments reject an unapproved Backend override', () {
    final isNonProduction =
        FirebaseEnvironment.environment != 'production' ||
        FirebaseEnvironment.useEmulators;
    final pointsAtProduction =
        FirebaseEnvironment.apiBaseUrl.isNotEmpty &&
        Uri.parse(FirebaseEnvironment.apiBaseUrl).host ==
            Uri.parse(FirebaseEnvironment.productionApiUrl).host;
    if (isNonProduction && pointsAtProduction) {
      expect(FirebaseEnvironment.validateBackendRouting, throwsStateError);
    } else {
      expect(FirebaseEnvironment.validateBackendRouting, returnsNormally);
    }
  });
}
