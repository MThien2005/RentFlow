---
name: RentFlow
description: A dark-first, platform-aware visual system for rental operations.
colors:
  blue-accent: "#155FC0"
  blue-accent-bright: "#3687FF"
  blue-cta-start: "#1F6FF0"
  blue-cta-end: "#145BD1"
  night-ground: "#050B14"
  night-panel: "#07111F"
  night-input: "#0B1726"
  night-border: "#1B2A3D"
  night-text: "#F3F6FC"
  night-muted: "#9AACC2"
  light-ground: "#F5F7FA"
  light-panel: "#FCFDFE"
  light-input: "#F7F9FC"
  light-border: "#E2E8F0"
  light-text: "#14263C"
  light-muted: "#62748A"
  night-scrim: "#03101E"
  night-error: "#FF9299"
  light-error: "#B42336"
  white-text: "#FFFFFF"
  night-toggle: "#091728B3"
  room-ground: "#080F1C"
  room-surface: "#101B2D"
  room-primary: "#2878F0"
  room-cyan: "#16C7C2"
  room-border: "#26364D"
  room-secondary: "#94A3B8"
typography:
  display:
    fontFamily: "RentFlowDisplay"
    fontSize: "31px"
    fontWeight: 800
    lineHeight: 1.15
    letterSpacing: "-0.7px"
  body:
    fontFamily: "SF Pro, Roboto, sans-serif"
  label:
    fontFamily: "SF Pro, Roboto, sans-serif"
rounded:
  provider: "14px"
  field: "15px"
  toggle: "24px"
  panel: "32px"
spacing:
  xs: "8px"
  sm: "12px"
  md: "16px"
  lg: "24px"
  xl: "32px"
components:
  auth-panel-dark:
    backgroundColor: "{colors.night-panel}"
    rounded: "{rounded.panel}"
    padding: "16px 23px 8px"
  auth-panel-light:
    backgroundColor: "{colors.light-panel}"
    rounded: "{rounded.panel}"
    padding: "16px 23px 8px"
  auth-field-dark:
    backgroundColor: "{colors.night-input}"
    textColor: "{colors.night-text}"
    rounded: "{rounded.field}"
    padding: "16px 15px"
  auth-field-light:
    backgroundColor: "{colors.light-input}"
    textColor: "{colors.light-text}"
    rounded: "{rounded.field}"
    padding: "16px 15px"
  button-primary:
    backgroundColor: "{colors.blue-cta-start}"
    textColor: "#FFFFFF"
    rounded: "{rounded.field}"
    height: "54px"
  provider-unavailable-dark:
    backgroundColor: "{colors.night-input}"
    textColor: "{colors.night-muted}"
    rounded: "{rounded.provider}"
    height: "54px"
  provider-unavailable-light:
    backgroundColor: "{colors.light-input}"
    textColor: "{colors.light-muted}"
    rounded: "{rounded.provider}"
    height: "54px"
  mode-tabs:
    backgroundColor: "{colors.night-panel}"
    textColor: "{colors.night-text}"
    height: "50px"
  mode-tabs-light:
    backgroundColor: "{colors.light-panel}"
    textColor: "{colors.light-text}"
    height: "50px"
  theme-toggle:
    backgroundColor: "{colors.night-toggle}"
    textColor: "{colors.white-text}"
    rounded: "{rounded.toggle}"
    size: "48px"
  rentflow-mark:
    textColor: "{colors.white-text}"
    size: "42px"
---

# Design System: RentFlow

## Overview

**Creative North Star: “The Night-Lit Welcome”**

The login screen pairs a quiet apartment-at-night photograph and warm window light with a restrained navy form surface. The screen starts in dark mode; a deliberate theme control exposes the supported light palette. The user-pinned direction is: “Dark Premium. Modern Real Estate SaaS. Giao diện Flutter Mobile. Bám sát bố cục hình tham chiếu thứ hai. Sang trọng, tối giản, hiện đại.”

The photo and supplied RentFlow roof mark establish the brand; the form stays the clearest, most legible part of the screen. `RentFlowLogo` uses the user's `assets/images/rentflow_logo.png` mark and renders the white/cyan wordmark in Flutter. The supplied Vietnamese supporting line remains “Quản lý nhà trọ của bạn dễ dàng hơn.”

**Key Characteristics:**
- Night facade, warm residential light, and a deep navy overlapping panel.
- One precise blue family for selection, focus, links, and the primary action.
- Platform-native controls and honest service feedback.

## Colors

The blue family carries action and focus; the night palette is the default, with a complete light palette available through the in-app theme toggle. Exact values are normative in the frontmatter.

### Primary
- **RentFlow Blue:** `blue-accent` marks focus and selection; `blue-accent-bright` supports dark-mode links and the roofline mark. The primary action uses the `blue-cta-start` to `blue-cta-end` gradient.

### Neutral
- **Night surfaces and type:** `night-ground`, `night-panel`, and `night-input` separate the page, form, and fields; `night-border` stays restrained. `night-text` and `night-muted` carry primary and supporting text.
- **Light surfaces and type:** `light-ground`, `light-panel`, and `light-input` retain the same hierarchy in light mode, with `light-border`, `light-text`, and `light-muted` for boundaries and copy.
- **Legibility and validation:** `night-scrim` darkens the photograph; `night-error` and `light-error` identify invalid fields.

**The Single Blue Rule.** On authentication screens, keep blue tied to interactive meaning; do not add a second decorative accent.

## Typography

**Display Font:** `RentFlowDisplay`, the Flutter family mapped to Montserrat assets.
**Body Font:** Platform text roles: Cupertino system text on iOS and Material 3 roles on Android.

**Character:** The bundled geometric face gives the wordmark and welcome headline a confident display voice. Form content follows system roles so platform text scaling remains available.

### Hierarchy
- **Display** (requested weight 800, 31 logical px, 1.15 line height): the welcome headline. The bundled family includes Montserrat SemiBold (600) and Bold (700).
- **Wordmark** (700, 17 logical px): RentFlow beside the 42 px RF mark; this wordmark opts out of text scaling to preserve the lockup.
- **Body, title, supporting, and control:** use the current platform's body, title, supporting, and action/label roles rather than fixed per-screen sizes.

**The System Role Rule.** Keep form labels and entered text in adaptive platform roles; reserve `RentFlowDisplay` for brand display moments.

## Layout

The login viewport places the hero artwork at 49% of available height and begins the overlapping panel between 36% and 44%, with the panel's top edge at a broad radius. The form is centered and capped at 470 logical px, with 23 px horizontal inset and a 16 px top inset. Fields use a 10 px rhythm.

The panel is safe-area aware and scrolls above the keyboard. When the keyboard opens, the hero reduces to 24% height, the panel begins at 15%, and the logo, theme control, and welcome headline collapse. Provider options sit side by side when content width is at least 320 px and text scale is at most 1.25; otherwise they stack. Text scaling also increases the panel's resting top offset, up to 44%.

## Elevation & Depth

Depth comes from the real night-facade photograph, a dark gradient scrim, and the panel overlap. Surfaces have restrained borders and no decorative drop shadows. The welcome headline alone uses a soft text shadow for contrast over the photograph.

## Shapes

The panel has a 32 px top radius. Inputs and the primary action use 15 px corners; provider controls use 14 px corners; the theme control is circular. Borders stay thin and low contrast at rest, then the field border shifts to the blue accent on focus. The RF roofline geometry is a crisp, code-drawn mark.

## Components

### Auth panel and mode tabs
- The panel uses the active theme surface, a subtle top border, and a 16/23/8 px top/horizontal/bottom inset.
- Sign-in and registration share a two-tab row with a thin divider and a 2.5 px blue indicator. The indicator moves over 220 ms.
- Switching modes fades and rises the fields while the form resizes; the “Remember me” checkbox and its label both toggle the same state.

### Inputs and primary action
- Fields are filled, outlined, and at least 55 px tall on iOS. Focus and validation replace the resting border color; password visibility is an adjacent native control.
- The 54 px primary action uses a left-to-right blue gradient, white platform-role text, and a forward arrow.

### Provider options and service state
- Google and phone options remain visible with the exact status “Chưa cấu hình” and are disabled. The only working sign-in is the local `MockAuthRepository` demo account; Google, phone, production authentication, and recovery are not connected. Registration and recovery report their unavailable service state.

### Platform behavior
- Android uses Material controls; iOS uses Cupertino controls for the theme switch, tabs, fields, and actions. `Checkbox.adaptive` follows the platform. The screen honors safe areas, keyboard insets, and user text scaling.

## Owner room inventory and details

The room list and room detail are Operate surfaces: keep the provided mobile
reference's dense, scan-friendly layout, dark navy surfaces, restrained borders,
blue actions, and teal occupancy state. The room-specific tokens are
`room-ground`, `room-surface`, `room-primary`, `room-cyan`, `room-border`, and
`room-secondary`; the existing shared owner bottom navigation remains the
navigation control for the list.

The list's search covers room code and tenant name. Property and occupancy
filters are explicit, while occupancy, expiring-contract, and open-repair
counts are derived from the room repository rather than from UI constants.
The detail view resolves property, tenant, contract, invoice, reading, and
repair records by their foreign-key IDs. Editing and quick-create actions write
to the same in-memory mock repository used by both room screens.

`assets/images/room_sample.png` is a local crop of the bedroom photograph in
the user-supplied room-screen reference. It is sample display media, not a
property-specific customer photograph. The demo currently has one supplied
room photograph, so the detail gallery truthfully shows `1/1`; zoom is
available and the previous/next controls remain disabled until more images are
provided.

## Owner dashboard

The owner home is a fixed Dark Premium surface, including when Login is set to
light mode. A night apartment image reused from the existing RentFlow login
artwork sits behind the greeting; the supplied `assets/images/rentflow_logo.png`
mark and white/cyan wordmark anchor the header. Four compact portfolio metrics
lead into the monthly revenue card, open work queue, management shortcuts, and
the persistent five-destination navigation. Cards use shared navy surfaces
and fine borders, blue for actions, teal for positive occupancy, and semantic
red, amber, and blue for task states.

Dashboard counts and the 45,000,000 đ monthly revenue come from the local
`MockOwnerDashboardRepository`. The 12.5% growth and line chart are explicitly
illustrative. Total revenue is shown as “Chưa tổng hợp” because no source value
was supplied. The apartment photo and brand mark are local raster assets; no
new dashboard imagery is introduced.

## Owner service management

The service list follows the supplied four-screen mobile reference: compact
RentFlow header, name search and billing filter, three status tabs, and readable
service rows with a distinct icon, fee basis, rate, status, and action menu.
Creation uses a three-step indicator and one mutually-exclusive scope at a time:
all owner properties, selected properties, or selected rooms. The room picker
expands the existing property records and lets Owners select multiple rooms.
Details show the current scope, applied room count, and mock invoice count.

Service screens use the shared theme in both light and dark modes. Navy
surfaces, blue actions, teal active state, and the existing RentFlow logo carry
the established visual system. The Owner navigation reuses the reference's
service slot; invoices remain available in “Thêm”. Search, status tabs, fee
filters, creation, editing, scope selection, and pause/restore update only the
local mock repository. They do not calculate charges or change historical
invoices.

## Do's and Don'ts

### Do:
- **Do** preserve the supplied Vietnamese supporting line and the pinned Dark Premium direction.
- **Do** keep all touch targets at least 48 logical px and preserve the scrollable form above the keyboard.
- **Do** keep provider status and unavailable-auth feedback truthful until a provider is configured.

### Don't:
- **Don't** add decorative shadows, extra accent colors, or a replacement logo asset.
- **Don't** style provider options as active or imply that sign-in, registration, phone, Google, or recovery is connected.
