# CalmWatch — Caregiver Companion App

Flutter app built from your mockups. **Login is back in, but simplified** —
there's only one role now, **Guardian**. The old Parent / Caregiver / Super
Admin selector is gone entirely; anyone who signs in is a Guardian.

## What's included

| Screen | Notes |
|---|---|
| Login | Real credential check against `AccountsState` — unknown email, pending invite, and wrong password are all handled distinctly. "Signing in as Guardian" badge instead of a role selector. Seeded demo login: `sarah.chen@email.com` / `password123`. |
| Trigger Onboarding | Shown the moment "Sign up" is tapped on Login — **before** the account form. Asks what tends to overwhelm the child using the same checklist as Profile > Sensory Triggers. "Skip for now" moves on without answering; either way it can be edited later from Profile. |
| Sign Up | Comes after Trigger Onboarding. Creates the account; the signed-up Guardian becomes the primary Care Team entry. Goes straight to Pair Device next. |
| Accept Invite | Shown automatically when someone tries to sign in with an invited-but-not-yet-activated email; they set a password to finish joining. |
| Forgot Password | Real (local) two-step reset: look up email, set a new password. |
| Terms of Service / Privacy Policy | Full real pages (generic starter legal text — have it reviewed before real use), linked from Login. |
| Pair Device (QR Scan / Enter ID) | Real camera scanning via `mobile_scanner`; both the QR and typed-ID paths validate against the `CW-<model>-<hex>` format. **Only shown once** — successful pairing sets `DeviceState.isPaired = true`, so every login/sign-up/accept-invite after that skips straight to the main app instead of re-pairing. |
| Dashboard | State ring, connection status bar, vitals grid, 6-hour trend chart, suggested interventions. **Long-press the state ring** to cycle through Calm → Mild → Elevated → Overwhelmed for demo purposes. |
| Device Offline | Shown automatically whenever `DeviceState.connected == false`; "Retry Connection" simulates a 2s reconnect. |
| History | ⚠️ No mockup was provided for this tab — simple placeholder timeline in the same visual language. Swap it out once you have a real design. |
| Notifications | Full list with unread dot, type-specific icons, "Mark all read". |
| Profile | View/Edit toggle, editable Care Notes, **Sensory Triggers setup**, **Care Team fully editable** (add/edit/remove members, invite as Guardian with email), Paired Device card, Sign Out. |
| Sensory Triggers | Checklist of common triggers (grouped by category) plus custom free-text ones. Feeds the Dashboard's suggested-interventions hint and is the profile a real firmware integration would sync to the watch. |
| Account Settings | Edit name/email/phone, change-password dialog. |
| Privacy & Data | Sharing toggles, export-data, and a **real delete-account** flow (removes the account and signs out). |
| Notifications (settings) | Per-alert-type toggles, quiet-hours time range pickers. |
| Help & Support | FAQ accordion, **real `mailto:` support link**, app version. |

## What happens when you sign in

`login_screen.dart` checks the entered email/password against
`AccountsState` and lands in one of four outcomes:

1. **Unknown email** — `AccountsState.findByEmail()` finds nothing.
   Error shown right on the Login screen: *"No account found for that
   email."* Nothing else happens; you stay on Login.
2. **Pending invite** — the email exists but `account.active == false`
   (they were invited from someone's Care Team and haven't set a
   password yet). Instead of an error, they're redirected to the
   **Accept Invite** screen to set one. Once that succeeds they're
   logged in and hit the same `isPaired` check as everyone else.
3. **Wrong password** — the email exists and is active, but
   `account.password != password`. Error shown on Login: *"Incorrect
   password."* You stay on Login and can retry or tap Forgot password.
4. **Correct match** — email is active and the password matches.
   Proceeds to the `isPaired` check (see the Pair Device row above) and
   on to either Pair Device or straight into the main app.

## Project structure

```
lib/
  main.dart                       # entry point, providers, starts at Login
  theme/app_theme.dart            # colors, text styles, card decoration
  models/models.dart              # StressState, VitalsSnapshot, ChildProfile, CareTeamMember, etc.
  state/app_state.dart            # AuthState, AccountsState, DeviceState, NotificationsState, ProfileState, SettingsState
  utils/name_utils.dart           # shared initials-from-name helper
  widgets/trigger_checklist.dart  # shared checklist used by onboarding + settings
  screens/auth/                   # login, sign up, accept invite, forgot password
  screens/onboarding/              # trigger questionnaire shown right after sign-up
  screens/legal/                  # terms of service, privacy policy
  screens/auth/login_screen.dart  # Guardian-only sign-in
  screens/pairing/                # QR Scan + Enter ID
  screens/shell/main_shell.dart   # bottom nav shell
  screens/dashboard/
  screens/history/
  screens/notifications/
  screens/profile/                 # profile view/edit + trigger_setup_screen.dart
  screens/settings/                # Account, Privacy & Data, Notifications, Help & Support
```

## Setup

This container doesn't have the Flutter SDK, so the project was hand-built
(no `android/`, `ios/`, etc. scaffolding). To run it:

1. Make sure the Flutter SDK is installed locally (`flutter --version`).
2. Create a fresh app shell and drop this `lib/` + `pubspec.yaml` + `assets/` into it:
   ```bash
   flutter create calmwatch_app
   cd calmwatch_app
   # copy this project's lib/, pubspec.yaml, and assets/ over the generated ones
   flutter pub get
   ```
3. **Camera permission** (needed for QR scanning):
   - Android: add to `android/app/src/main/AndroidManifest.xml`, inside `<manifest>` and above `<application>`:
     ```xml
     <uses-permission android:name="android.permission.CAMERA" />
     ```
   - iOS: add to `ios/Runner/Info.plist`:
     ```xml
     <key>NSCameraUsageDescription</key>
     <string>CalmWatch needs the camera to scan your device's QR code.</string>
     ```
   - Android also needs `minSdkVersion 21+` in `android/app/build.gradle` (mobile_scanner requirement) — check `android { defaultConfig { minSdkVersion 21 ... } }`.
4. Generate the real app icon (instead of the default Flutter logo):
   ```bash
   dart run flutter_launcher_icons
   ```
5. `flutter run` to test on a connected device/emulator.

## Building an APK to share via Google Drive

Once the app runs fine with `flutter run`:

```bash
flutter build apk --release
```

The finished file is at:
```
build/app/outputs/flutter-apk/app-release.apk
```

Upload that one file to Google Drive and share the link. Whoever opens it
on an Android phone needs **Settings > Security > Install unknown apps**
enabled for whichever app they downloaded it from (Drive/Chrome) — that's
expected for anything installed outside the Play Store, not a bug.

Notes:
- No signing key is configured, so Gradle falls back to the Flutter debug
  key. That's fine for sharing a build with your team/testers; it is
  **not** what you'd use to publish on the Play Store later (that needs a
  proper release keystore).
- If the build fails on `minSdkVersion`, that's almost always the
  `mobile_scanner` requirement from step 3 above — bump it to 21+.
- `flutter build apk --release --split-per-abi` produces three smaller
  per-architecture APKs instead of one universal one, if file size matters
  more than a single shareable link.

## Firebase is now wired in

The app talks to real Firebase Auth + Cloud Firestore instead of the old
in-memory mocks:

- `services/auth_repository.dart` — Firebase Auth sign-in/sign-up/invite/
  accept-invite/password-reset/change-password/delete-account, plus the
  `users/{uid}` and `invites/{email}` Firestore docs that back them.
- `services/family_repository.dart` — everything else, scoped to one
  family: the child profile, care team, settings, live vitals, vitals
  history, and notifications, all under `families/{familyId}`.
- `state/app_state.dart` — same `ChangeNotifier` classes and (mostly) the
  same method names as before, now backed by the two repositories above.
  `DeviceState`, `ProfileState`, `NotificationsState`, and `SettingsState`
  each get an `attach(FamilyRepository)` call from `AuthState.loginAs()`
  once a family is known, and stream live updates from Firestore from
  then on.

**What changed in the auth flow, and why:** Firebase Auth won't let a
client ask "does this email exist?" before signing in (that would let
anyone enumerate accounts), so Login now tries the real sign-in first and
only checks the `invites` collection for a pending invite if that fails
with "user not found" — same three outcomes (unknown email / pending
invite / wrong password) as before, just derived the safer way. Forgot
Password now sends a real Firebase password-reset email instead of
letting anyone who knows an email set a new password inline. Change
Password requires re-entering the current one (Firebase requires
re-authentication for this). The account-settings email field is
read-only for now — changing a Firebase Auth email needs a verification
step this build doesn't implement yet.

### Firebase setup

This container has no Firebase project connected, so `lib/firebase_options.dart`
is a placeholder that will fail to connect. To make it real:

```bash
npm install -g firebase-tools   # if you don't have the Firebase CLI yet
firebase login
dart pub global activate flutterfire_cli
flutterfire configure
```

`flutterfire configure` walks you through picking/creating a Firebase
project, turns on Firestore + Authentication for it (enable the
Email/Password sign-in provider in the Firebase console → Authentication
→ Sign-in method if it isn't already on), registers this app for
Android/iOS, and overwrites `lib/firebase_options.dart` with your real
keys. Then:

```bash
firebase init firestore   # point it at the same project; accept the defaults
firebase deploy --only firestore:rules
```

deploys `firestore.rules` (already written — it scopes every family's
data to that family's own signed-in Guardians; see the comments in the
file for the one deliberately-open exception, the `invites` collection,
and why).

No `google-services.json` / `GoogleService-Info.plist` step is needed
beyond what `flutterfire configure` already does — it generates
`firebase_options.dart` from the same underlying config those files
would contain.

### Data model

```
users/{uid}                          name, email, phone, familyId, role
invites/{email}                      name, familyId, status (pending/accepted)
families/{familyId}
  .child                             name, age, dob, diagnosis, school,
                                     grade, homeroom, therapist, careNotes,
                                     knownTriggers
  .settings                          privacy + notification toggles, quiet hours
  .device                            deviceName, model, pairedDate
  /careTeam/{memberId}               name, role, phone, email, guardianStatus
  /notifications/{id}                type, title, description, unread, state
  /vitals/current                    live stress state + vitals + trend
  /vitalsHistory/{id}                one entry per state change (feeds History tab)
```

The QR scan's `onDetect` callback in `pair_device_screen.dart` still
validates the scanned text against the `CW-<model>-<hex>` format — swap
that regex if your real device IDs follow a different pattern. The
firmware side (ESP32-S3) isn't part of this Flutter project; once it
writes to `families/{familyId}/vitals/current` over Wi-Fi using the same
field names DeviceState writes, the app will pick up its readings with
no further changes.

## Before this handles real people's data

- Have an actual lawyer/compliance review `screens/legal/terms_screen.dart`
  and `privacy_policy_screen.dart` — they're realistic starter text, not
  vetted legal documents, especially given this touches a minor's
  health-adjacent data.
- Replace `support@calmwatch.app` / `privacy@calmwatch.app` with real
  addresses you control.
- The `invites` collection in `firestore.rules` is intentionally open
  (readable/writable pre-auth, since inviting/accepting both happen
  before the invited person has an account) — tighten it with App Check
  or a Cloud Function before a real launch; see the comment in that file.
- `AccountsState.deleteAccount()` only deletes the signer's own
  `users/{uid}` doc and Firebase Auth account, not their family's data or
  their entries on other families' Care Teams — add a Cloud Function for
  full cascade-delete before this handles real accounts.

