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
| `renter` | `Tenants` |
| `contract` | `Contracts`, `ContractMembers` |
| `service` | `Services`, `AppliedServices` |
| `utility` | `UtilityReadings`, `UtilityRates` |
| `bill` | `Invoices`, `InvoiceDetails` |
| `payment` | `PaymentTransactions` |
| `notification` | `Notifications`, `NotificationRecipients` |
| `assignment` | `AssignmentPermissions` |
| `maintenance` | `MaintenanceRequests` |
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
- Tenant, contract, bill, revenue, maintenance, notification, and task
  destinations still use the shared styled placeholder page. Bills remain
  reachable from the Owner “Thêm” directory.
