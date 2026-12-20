# CalmWatch System Overview

## Purpose

CalmWatch is a Flutter companion app for guardians who monitor a child's wellbeing with a CalmWatch wearable. The app provides account and family management, a child profile, sensory-trigger configuration, watch pairing and controls, notifications, and views of stress/vitals data.

This document describes the implementation in the current source tree. The firmware is a separate system; the BLE contract shared with it is documented in [ble_protocol_spec.md](ble_protocol_spec.md).

## Architecture

```mermaid
flowchart LR
    UI[Flutter screens and widgets] --> P[Provider ChangeNotifier state]
    P --> AR[AuthRepository]
    P --> FR[FamilyRepository]
    P --> PR[DevicePairingRepository]
    P --> BS[BleService]
    AR --> FA[Firebase Authentication]
    AR --> FS[Cloud Firestore]
    FR --> FS
    PR --> FS
    BS <-->|BLE GATT| W[CalmWatch wearable]
    FS -->|snapshot streams| P
    BS -->|connection and watch status| P
```

- `lib/main.dart` initializes Flutter and Firebase when the current platform has Firebase options, constructs the shared state objects, connects them to Provider, and starts at `LoginScreen`.
- Screens read and update state through Provider. State classes live in `lib/state/` and extend `ChangeNotifier`.
- Firebase-specific operations are kept in repositories under `lib/services/` rather than placed directly in screens.
- BLE hardware work is handled by the singleton `BleService`; `BleState` coordinates pairing, account association, and UI-facing connection state.

## Application Flow

### Sign in

1. The app opens on the Login screen.
2. `AccountsState` delegates sign-in to `AuthRepository`, which calls Firebase Authentication.
3. On success, `AuthState.loginAs` records the signed-in guardian and family ID, attaches the family-scoped state objects to Firestore streams, and associates the BLE state with the Firebase user.
4. The app opens the main shell. A saved watch is loaded and reconnects automatically; otherwise, the dashboard can lead the guardian through pairing.

If the credentials do not match, the repository checks for a pending invite where appropriate and returns a message for the Login screen. Password reset uses Firebase Auth's password-reset email flow.

### Create an account

The current sign-up sequence is:

1. Enter guardian name, email, and password details on `SignUpScreen`.
2. Enter the child's profile on `ChildProfileSetupScreen`.
3. Select sensory triggers on `TriggerOnboardingScreen`, or skip that step.
4. Return to the account form and create the Firebase account.

The account is created at the final step. The guardian form keeps its values while the child and trigger screens are open. The child profile and selected triggers are passed to `AuthRepository.signUp`, which creates the family record and the guardian's user record. A new account is then signed in and taken to the main shell.

### Main shell

`MainShell` keeps four primary tabs alive in an `IndexedStack`:

- **Dashboard:** watch connection, current wellbeing state, vitals, trends, and suggested interventions.
- **History:** stored vitals-history entries.
- **Alerts:** family notifications and unread state.
- **Profile:** child details, care notes, sensory triggers, care team, and paired-device management.

The dashboard's Control Panel is a separate route for sending screen commands to a connected watch. Account settings, privacy/data settings, notification settings, and help are reachable from the profile/settings surfaces.

## State Responsibilities

| State | Responsibility |
|---|---|
| `AuthState` | Current guardian session and family association; attaches or detaches family-scoped state. |
| `AccountsState` | Thin UI-facing wrapper over `AuthRepository`. |
| `ProfileState` | Child profile, care team, care notes, and known sensory triggers. |
| `DeviceState` | Current stress state, vitals/trend values, watch connection summary, and Firestore mirroring. |
| `BleState` | BLE permissions, scanning, connection, pairing, watch screen commands, and status flags. |
| `NotificationsState` | Notification stream, unread count, and mark-read actions. |
| `SettingsState` | Privacy settings, notification preferences, and quiet-hours values. |

After sign-in, `AuthState` creates a `FamilyRepository` for the guardian's family and attaches it to `ProfileState`, `DeviceState`, `NotificationsState`, and `SettingsState`. On sign-out, these states detach and clear family-specific data from memory.

## Firebase Data Model

`AuthRepository` handles authentication and guardian/invite records. `FamilyRepository` handles data scoped to one family. The main Firestore paths are:

```text
users/{uid}
  name, email, phone, familyId, role, pairedDevice

invites/{normalizedEmail}
  name, familyId, status

families/{familyId}
  ownerUid
  child: name, age, dob, diagnosis, school, grade, homeroom,
         therapist, careNotes, knownTriggers
  settings: privacy preferences, notification preferences, quiet hours
  device: deviceName, model, pairedDate

families/{familyId}/careTeam/{memberId}
  name, role, phone, email, guardianStatus, order

families/{familyId}/notifications/{notificationId}
  type, title, description, unread, state, timestamp

families/{familyId}/vitals/current
  state, stressScore, durationMinutes, vitals, trend, updatedAt

families/{familyId}/vitalsHistory/{entryId}
  state, stressScore, durationMinutes, vitals, trend, timestamp
```

Family profile, notification, settings, and vitals data is consumed through Firestore snapshot streams so state changes can appear in the UI without manually refreshing the screen. Updates are written through repository methods.

## Wearable and BLE Boundary

`BleService` wraps `flutter_reactive_ble` and owns platform permissions, adapter status, scanning, connection timeouts, reconnection, and local per-user paired-device caching. `BleState` loads a user's paired watch from Firestore through `DevicePairingRepository`; it uses the local cache as a fallback when Firestore is unavailable. A newly selected watch is saved only after its connection is confirmed.

The saved platform BLE ID may not work on another phone (for example, iOS can use a phone-specific identifier). When reconnecting, `BleState` first scans for the watch's stable advertised name, such as `CalmWatch-XXXX`. If it finds the watch, it caches the new phone-specific BLE ID locally and updates only that ID in the user's Firestore record, preserving the stable name and pairing timestamp. If name discovery fails, it falls back to the saved ID.

BLE discovery requires Android/iOS support, the necessary Bluetooth/location permissions, and an enabled Bluetooth adapter. Automatic reconnect uses exponential backoff, capped at 30 seconds, and stops after the configured retry limit. Initial pairing disables retries until the connection is verified.

The implemented protocol uses:

- A one-byte app-to-watch screen command.
- A three-byte watch-to-app status notification containing active screen, battery percentage, and charging/auto-alert/sensor-status flags.
- A two-second acknowledgement timeout for screen commands.

The current BLE status packet is not a heart-rate or GSR measurement packet. `DeviceState` currently initializes with sample vitals and includes a demo state-cycle helper. Live vitals and history in this app are read from and mirrored to Firestore; a firmware data path for streaming actual sensor measurements must be implemented separately before those readings can be treated as wearable-measured values.

## Configuration and Security Notes

- Firebase initialization is platform-specific. The current options file has Android configuration; web and iOS values are placeholders. Configure each platform with FlutterFire before using Firebase features there.
- Cloud Firestore must be enabled, Email/Password sign-in enabled in Firebase Authentication, and `firestore.rules` deployed to the same Firebase project.
- Family document reads and updates are restricted by the user's `users/{uid}.familyId` membership. The rules currently allow family creation by any signed-in user to support first-time signup.
- The `invites` rules currently allow unauthenticated reads, creates, and updates. This is intentionally permissive for the current invite flow and must be tightened, for example with trusted server-side code and App Check, before production use.
- A successful app build does not prove Firebase Console settings or deployed Firestore rules are correct; those must be checked in the Firebase project.

## Key Source Locations

```text
lib/main.dart                              App bootstrap and Provider wiring
lib/state/app_state.dart                   Auth, profile, device, notification, settings state
lib/state/ble_state.dart                   BLE pairing and connection state
lib/services/auth_repository.dart          Firebase Auth and guardian/invite operations
lib/services/family_repository.dart        Family-scoped Firestore operations
lib/services/device_pairing_repository.dart Per-user paired-watch persistence
lib/services/ble_service.dart              BLE platform and transport operations
lib/services/ble_protocol.dart             BLE UUIDs, commands, and status parsing
lib/screens/                               Login, onboarding, dashboard, profile, and settings UI
docs/ble_protocol_spec.md                  Firmware/app BLE protocol contract
firestore.rules                            Firestore access rules
```

> The root README contains older setup and onboarding descriptions in places. This overview follows the current source code and should be used for the present architecture and flow.
