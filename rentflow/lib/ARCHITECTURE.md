# RentFlow application architecture

The app is organized by feature. Each feature follows Clean Architecture and
contains its own presentation, domain, and data layers. Presentation state is
managed with BLoC/Cubit, and domain repositories are implemented in the data
layer.

```text
lib/
├── app/
│   ├── router/
│   │   ├── app_router.dart
│   │   ├── app_routes.dart
│   │   └── owner_sections.dart
│   └── theme/
│       ├── app_theme.dart
│       └── app_theme_cubit.dart
├── core/
│   ├── constants/
│   ├── errors/
│   ├── network/
│   ├── utils/
│   └── widgets/
├── features/
│   ├── auth/
│   ├── dashboard_owner/
│   ├── service/
│   │   ├── presentation/
│   │   ├── domain/
│   │   └── data/
│   └── <feature>/
│       ├── presentation/
│       │   ├── pages/
│       │   ├── widgets/
│       │   └── bloc/
│       ├── domain/
│       │   ├── entities/
│       │   ├── repositories/
│       │   └── usecases/
│       └── data/
│           ├── models/
│           ├── datasources/
│           └── repositories/
└── main.dart
```

The authentication screen is implemented under
`features/auth/presentation/`. The app-wide light/dark mode is managed by
`app/theme/app_theme_cubit.dart`.

## Features and related data tables

| Feature | Related tables |
| --- | --- |
| `auth` | `Users` |
| `user` | `Users`, `Tenants` |
| `house` | `Properties` |
| `room` | `Rooms` |
| `renter` | `Tenants` (Owner tenant management: list, detail tabs, add/edit; reads rooms/contracts/invoices through `RoomRepository`) |
| `contract` | `Contracts`, `ContractMembers` (Owner list/detail, read-only, built on `RoomRepository` and `RenterRepository`) |
| `service` | `Services`, `AppliedServices` |
| `utility` | `UtilityReadings`, `UtilityRates` |
| `bill` | `Invoices`, `InvoiceDetails` (Owner list/detail and mark-as-paid; `InvoiceDetails` lines are derived from the mock invoice total) |
| `payment` | `PaymentTransactions` |
| `notification` | `Notifications`, `NotificationRecipients` |
| `assignment` | `ManagerAssignments`, `AssignmentPermissions` (Owner manager list/detail/form and permissions; mock repository only, no Firebase Auth account is created; use cases enforce Owner-only changes and `CheckManagerAccess` for manager scope) |
| `maintenance` | `MaintenanceRequests` (Owner list/detail with accept, complete and reject) |
| `revenue` | Derived from `Invoices`; only paid invoices count as collected revenue (Owner report by period, source and property) |
| `activity` | `ActivityLogs` |

## Dependency direction

```text
presentation (BLoC/Cubit) -> domain (use cases and repository contracts)
data (data sources and repository implementations) -> domain contracts
```

Keep framework and storage details in `data`. The `domain` layer should not
depend on Flutter or on a specific backend. BLoC/Cubit calls use cases, while
the data repositories implement the interfaces declared in the domain layer.

## Current demo flow

- `app/router/AppRouter` is the single named-route entry point. Owner routes are
  guarded by the authenticated owner state in `AuthCubit`.
- `features/auth` exposes an `AuthRepository` contract. The current
  `MockAuthRepository` validates the local demo credentials and can later be
  replaced by a Firebase-backed repository without changing the login UI.
  The Owner demo is `admin123` / `admin123`; the Tenant demo is
  `tenant123` / `tenant123`. The selected role must match the demo account.
  Tenant sign-in opens `features/tenant/dashboard/`; Tenant sessions cannot
  navigate to Owner routes.
- `features/tenant/` groups its dashboard, room, contract, bill, payment,
  maintenance, notification, and account modules separately. The dashboard
  uses a Tenant-specific mock repository with linked room, property, contract,
  and invoice records. Other Tenant destinations are placeholders; no billing
  or payment operations are performed. `tenant/contract/` (list and detail)
  and `tenant/bill/` (invoice list and detail) each have their own
  domain/data/presentation layers and mock repositories scoped to the signed-in
  Tenant; payment and PDF download actions are placeholders.
  `tenant/maintenance/` currently holds the repair-request creation form: the
  room comes from the Tenant's active contract, and `MaintenanceRequestModel`
  maps a draft to a `MaintenanceRequests` document (kept in memory by the mock
  repository, no Firebase). `tenant/account/` holds the Tenant profile screens
  (account, edit profile, settings) backed by `MockTenantAccountRepository`;
  theme switching reuses `AppThemeCubit` and sign-out reuses `AuthCubit`.
- `features/dashboard_owner` loads its summary through a domain use case and
  repository. `MockOwnerDashboardRepository` supplies local sample values only;
  it does not read or write Firebase or Firestore.
- `features/room` provides the Owner room list and detail routes. Its
  `RoomCubit` uses the `RoomRepository` contract, implemented by
  `MockRoomRepository` and one app-scoped `MockRoomDataSource`. Properties,
  rooms, tenants, contracts, invoices, utility readings, and repair requests
  are linked by IDs in that source. Search, filters, room counts, edits,
  tenancy creation, readings, invoices, and repair requests all use the same
  in-memory data source; no Firebase or Firestore connection is present. Rooms
  store rent but not a deposit; the deposit is entered and stored on the
  contract when a tenancy is created.
- `features/property` provides property management and property detail routes.
  `PropertyCubit` uses `PropertyRepository`, implemented by
  `MockPropertyRepository` over the same app-scoped `MockRoomDataSource` as the
  room feature. Property counts, occupancy, current-month invoices, and revenue
  are derived from linked property and room records. Property edits and room
  additions are reflected by both features; deletion is blocked while rooms
  remain linked.
- `features/service` provides the service list, search and filters, creation,
  scope selection, detail, edit, and pause/restore controls. Its
  `MockServiceRepository` keeps service records in memory and reads property
  and room options through the existing `RoomRepository`; it does not create
  billing records or write Firebase.
- Owner revenue, contract, bill, and maintenance screens are implemented over
  the mock `RoomRepository`/`RenterRepository` and are reachable from the Owner
  “Thêm” directory. Notification and task destinations still use the shared
  styled placeholder page.

## Manager module (`lib/features/manager/`)

- Demo account: `manager123` / `manager123` (tab "Chủ nhà / Quản lý", button "Dùng tài khoản quản lý viên"). Login opens `/manager/home`; Owner routes stay Owner-only.
- `app/router/manager_router.dart` handles every `/manager/*` route. Each page is wrapped by `ManagerGate`, which re-resolves the assignment (`ResolveManagerAccess`) and denies pending, suspended or unassigned managers.
- Data access goes through scoped decorators (`ManagerBillRepository`, `ManagerContractRepository`, `ManagerMaintenanceRepository`, `ManagerRenterRepository`, `ManagerScopedRoomRepository`). They check the granted `ManagerPermission` and filter to the assigned property in the data layer.
- Bill, contract and maintenance screens reuse the Owner pages/cubits with a Manager bottom bar and detail route; mark-paid and status updates are shown only when permitted.
- Renters are read-only for Managers. Notifications are derived from live (mock) data. Data is still mock; no Firebase.
