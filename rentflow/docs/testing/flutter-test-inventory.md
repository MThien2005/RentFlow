# Flutter test inventory

Captured: 2026-12-22
Command: `flutter test --reporter=json`

- Executed test cases: 151 (suite-load events excluded)
- Passed: 151
- Failed: 0
- Skipped: 0
- Test files: 37

Counts are derived from the JSON reporter: suite discovery/load events are not test cases.

| Test file | Executed cases |
|---|---:|
| `test/core/utils/vn_format_test.dart` | 2 |
| `test/features/assignment/manager_usecases_test.dart` | 4 |
| `test/features/auth/auth_session_cubit_test.dart` | 8 |
| `test/features/auth/firebase_auth_repository_test.dart` | 6 |
| `test/features/auth/login_page_test.dart` | 7 |
| `test/features/bill/invoice_creation_lifecycle_test.dart` | 1 |
| `test/features/bill/invoice_creation_page_test.dart` | 4 |
| `test/features/bill/invoice_creation_test.dart` | 4 |
| `test/features/bill/invoice_money_calculator_test.dart` | 3 |
| `test/features/bill/invoice_rent_calculator_test.dart` | 6 |
| `test/features/bill/owner_bill_list_empty_state_test.dart` | 1 |
| `test/features/contract/owner_contract_create_test.dart` | 3 |
| `test/features/maintenance/owner_maintenance_cubit_test.dart` | 3 |
| `test/features/maintenance/owner_repair_request_model_test.dart` | 5 |
| `test/features/manager/manager_access_test.dart` | 4 |
| `test/features/manager/manager_flow_test.dart` | 4 |
| `test/features/manager/operation_context_test.dart` | 3 |
| `test/features/notifications/notification_center_test.dart` | 1 |
| `test/features/notifications/notification_pages_test.dart` | 2 |
| `test/features/property/mock_property_repository_test.dart` | 5 |
| `test/features/property/property_cubit_session_test.dart` | 4 |
| `test/features/property/property_image_test.dart` | 7 |
| `test/features/property/property_screen_state_test.dart` | 7 |
| `test/features/renter/renter_list_cubit_test.dart` | 4 |
| `test/features/room/mock_room_repository_test.dart` | 4 |
| `test/features/room/room_firestore_flow_test.dart` | 7 |
| `test/features/room/room_invoice_navigation_test.dart` | 1 |
| `test/features/room/room_utility_billing_config_model_test.dart` | 3 |
| `test/features/service/service_list_page_test.dart` | 2 |
| `test/features/service/service_model_test.dart` | 4 |
| `test/features/tenant/account/update_tenant_profile_test.dart` | 1 |
| `test/features/tenant/bill/tenant_bill_cubit_test.dart` | 3 |
| `test/features/tenant/contract/tenant_contract_repository_test.dart` | 3 |
| `test/features/tenant/dashboard/tenant_dashboard_repository_test.dart` | 1 |
| `test/features/tenant/tenant_session_memory_test.dart` | 2 |
| `test/features/utility/utility_rate_model_test.dart` | 2 |
| `test/widget_test.dart` | 20 |

The earlier reported totals 181, 147, and 151 are not all independently reproducible from archived reports in this workspace. Git history does not show removed test files in the checked range; 151 is the current runner case count and this inventory is the baseline going forward.
