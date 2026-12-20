# CalmWatch app — v1.1 changes

Firebase is untouched: `firebase_options.dart`, `firestore.rules`, and the
auth / family / pairing repositories are byte-identical to the original.
Firestore documents keep the same shape (`state`, `stressScore`,
`durationMinutes`, `vitals`, `trend`).

## Real data from the watch
- `ble_protocol.dart`: new Vitals characteristic (`6e400004-…`) + `WatchVitalsPayload` parser.
- `ble_service.dart`: subscribes to vitals after connecting; a v1.0 watch that lacks it is handled silently.
- `app_state.dart` (`DeviceState`): live readings replace the demo values. Firestore writes are throttled
  (state change, or every 10 s) so a 2 s stream doesn't flood the database. History still gets one entry per state change.
  Child name in alert notifications now comes from the real profile instead of "Emma Chen".
- Demo long-press on the hero card still works, but only while no live data is flowing.

## New look and flow
- Dashboard: gradient hero with a stress gauge (colour follows the state), LIVE badge, watch health card,
  one-tap Calming mode / Watch home / All screens, vitals with "no reading" hints, trend with peak/average,
  trigger chips in suggestions, staggered fade-in.
- Navigation: Material 3 NavigationBar; an alert banner appears on any tab when the state is
  elevated/overwhelmed and jumps back to the live view.
- Offline / unpaired views rewritten with clear next steps.
- Motion is gentle and turns off under the phone's "reduce motion" setting. Semantics labels added.
- `test/live_vitals_test.dart`: parser and score-band tests.

## Not verified here
No Flutter SDK was available in the build environment, so the app was syntax-checked but not compiled or run.
Run `flutter pub get && flutter analyze && flutter test` first.

## v1.2 — Watch style
- New screen: Dashboard header palette icon > "Watch style" (`lib/screens/watch_style/`).
  Pick a theme (6), clock design (Classic / Stacked / Mascot), accent colour, 12/24 h, heart-rate chip and
  brightness, with a live preview. Changes go to the watch automatically; the watch remembers them.
- New BLE characteristic `6e400005-…` (read / write / notify, 6 bytes) — needs the matching firmware.
  With older firmware the screen still previews but says the watch doesn't support styles yet.
- Theme colours live in `lib/models/watch_themes.dart` and mirror the firmware tables.
- Firebase untouched; the style is stored on the watch, not in the cloud.

## v1.3 — Customize watch (icons, display, hardware)
The "Watch style" screen is now **Customize watch** (Dashboard header palette icon). New sections:
- **Icons:** mascot (bear / cat / bunny / star / moon), battery display (icon + %, icon, %, hidden),
  Bluetooth icon, date, or the child's name instead of the date (max 10 ASCII characters).
- **Display:** screen timeout (never / 15 / 30 / 60 s), wake on wrist motion, flip screen 180°.
- **Vibration:** on/off, strength, and a "Test vibration" button.
- **Status light:** the onboard RGB light follows the watch's state (off by default), brightness, "Test light".
- **Alert sensitivity:** low / normal / high.
New BLE characteristics (need the matching firmware): `6e400006-…` controls (read/write/notify, 18 bytes) and
`6e400007-…` actions (write, 1 byte). Everything is saved on the watch; Firebase is untouched.
