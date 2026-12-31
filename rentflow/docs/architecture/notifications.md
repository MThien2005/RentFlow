# Notification center

## Shared behavior

Owner, Manager and Tenant use the same `NotificationCenter` presentation widget
and the existing `NotificationRepository` stream. Category chips filter that
stream; they do not switch data sources. A long press starts selection for the
current tab. Changing tabs clears the selection. Realtime notifications that
arrive while selecting remain unselected.

The selection AppBar exposes select all in the current tab, clear selection,
mark selected unread notices as read, delete selected notices, and cancel
selection. The non-selection menu exposes mark all read and delete all. Delete
operations show the number and scope before continuing; mark-read operations do
not show a confirmation dialog.

## Data and authorization

`FirestoreNotificationRepository` keeps the existing per-notification access
checks for read state. Owner and Tenant personal notices update their own
`Notifications` document. Manager derived notices keep their per-Manager
`ManagerNotificationReads` markers. Hiding a notice uses the existing
`DELETE /api/lifecycle/notifications/:notificationId` Backend route, which
checks the recipient and hides scoped Manager events without changing their
source business documents.

Bulk operations are bounded to groups of ten and call those same authorized,
idempotent single-item operations. A partial failure is reported with completed
and failed counts; successful operations remain applied and the live stream is
the source of truth for retrying the remaining notices. Deleting a notification
does not delete invoices, contracts, payment transactions, maintenance requests
or any other business data.

No Firestore Rules or Backend changes are required for this presentation
upgrade.

## Verification status

Widget tests cover filtering/opening, long-press selection, selection reset on
tab change, selecting all in the active tab, bulk mark-read, confirmed delete,
delete-all scope and realtime arrivals not becoming selected. AppRouter/HTTPS
Staging acceptance passed for Owner, Tenant and a separate Manager account
created through the Owner invitation and existing activation flow. Manager
tests confirmed unread badge changes, tab synchronization, bulk actions,
cross-account denial, Owner revocation, API 403 and Firestore denial after
revocation. The separate Manager account and test fixtures were removed; the
pre-existing revoked Manager assignment was preserved.

The two local Simulator sessions now run the app with default Production
configuration and show the authenticated Owner and Tenant interfaces. No
Backend or Firestore Rules deployment was needed because neither changed. This
does not represent a new store release.
