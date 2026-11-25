# RentFlow Owner Service Management

Mode: Operate. Scope: service list, create, scope selection, edit, and detail on
the authenticated Owner mobile app. Owners need to scan current service rates
and status, filter quickly, choose properties or rooms, then inspect or adjust
a service.

## Direction contract

THESIS: Make service status and billing basis readable in one glance, then keep
scope selection explicit before saving.

OWN-WORLD: Continue RentFlow's theme-aware navy and light surfaces, blue primary
actions, teal active state, thin borders, and supplied RentFlow mark. Follow the
user's four-screen reference for density and hierarchy. The reference is a UI
contract; use the app's existing responsive Flutter components and typography.

STORY: Four local mock services lead to an accessible create flow: basic
information, one of three mutually-exclusive application scopes, and a
completion/detail view. The shared room repository provides the three
properties and their real mock room records. No Firebase writes or billing
effects occur.

FIRST VIEWPORT: The list header, search and filter, status tabs, and first
service cards fit within the scrollable content above the Owner navigation.
Creation and detail screens keep the primary action visible above the keyboard
and adapt to iOS/Android navigation conventions.

FORM: Code-led extension of the established RentFlow system using the attached
reference and shared theme. No new raster assets.
