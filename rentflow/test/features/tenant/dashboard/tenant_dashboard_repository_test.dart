import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/tenant/dashboard/data/repositories/mock_tenant_dashboard_repository.dart';

void main() {
  test(
    'dashboard records belong to the demo tenant and link together',
    () async {
      final repository = MockTenantDashboardRepository();
      final dashboard = await repository.getDashboard('demo-tenant');
      expect(dashboard, isNotNull);
      expect(dashboard!.contract.tenantId, 'demo-tenant');
      expect(dashboard.contract.roomId, dashboard.room.id);
      expect(dashboard.room.propertyId, dashboard.property.id);
      expect(dashboard.invoice?.contractId, dashboard.contract.id);
      expect(await repository.getDashboard('other-tenant'), isNull);
      expect(await repository.hasLinkedProfile('demo-tenant'), isTrue);
      expect(await repository.hasLinkedProfile('new-user'), isFalse);
    },
  );
}
