import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'app/rentflow_app.dart';
import 'core/network/firebase_environment.dart';

// Keep the standard Flutter template name available to existing entry points.
class MyApp extends RentFlowApp {
  const MyApp({
    super.authRepository,
    super.propertyRepositoryBuilder,
    super.roomRepositoryBuilder,
    super.ownerMaintenanceRepositoryBuilder,
    super.contractRepositoryBuilder,
    super.tenantContractRepository,
    super.tenantDashboardRepository,
    super.tenantBillRepository,
    super.tenantMaintenanceRepository,
    super.serviceRepositoryBuilder,
    super.utilityRateRepositoryBuilder,
    super.ownerDashboardRepository,
    super.restoreSession,
    super.key,
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
    await FirebaseEnvironment.initialize();
  }
  runApp(const RentFlowApp());
}
