import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'state/app_state.dart';
import 'state/ble_state.dart';
import 'theme/app_theme.dart';
import 'screens/auth/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final firebaseOptions = DefaultFirebaseOptions.currentPlatformOrNull;
  if (firebaseOptions != null) {
    await Firebase.initializeApp(options: firebaseOptions);
  } else {
    debugPrint(
      'Firebase is not configured for this platform. '
      'Run `flutterfire configure` for the target platform before using Firebase features.',
    );
  }

  final bleState = BleState();
  final deviceState = DeviceState();
  final profileState = ProfileState();
  final notificationsState = NotificationsState();
  final settingsState = SettingsState();
  final authState = AuthState();

  // Once a Guardian signs in and their familyId is known, AuthState wires
  // these four up to that family's Firestore data (see AuthState.loginAs
  // in state/app_state.dart).
  authState.linkStates(
    device: deviceState,
    profile: profileState,
    notifications: notificationsState,
    settings: settingsState,
    ble: bleState,
  );

  await bleState.init();
  await deviceState.init();
  runApp(CalmWatchApp(
    bleState: bleState,
    deviceState: deviceState,
    profileState: profileState,
    notificationsState: notificationsState,
    settingsState: settingsState,
    authState: authState,
  ));
}

class CalmWatchApp extends StatelessWidget {
  final BleState bleState;
  final DeviceState deviceState;
  final ProfileState profileState;
  final NotificationsState notificationsState;
  final SettingsState settingsState;
  final AuthState authState;

  const CalmWatchApp({
    super.key,
    required this.bleState,
    required this.deviceState,
    required this.profileState,
    required this.notificationsState,
    required this.settingsState,
    required this.authState,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: authState),
        ChangeNotifierProvider(create: (_) => AccountsState()),
        ChangeNotifierProvider.value(value: deviceState),
        ChangeNotifierProvider.value(value: bleState),
        ChangeNotifierProvider.value(value: notificationsState),
        ChangeNotifierProvider.value(value: profileState),
        ChangeNotifierProvider.value(value: settingsState),
      ],
      child: MaterialApp(
        title: 'CalmWatch',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        // Everyone who signs in is a Guardian — no role selector, no
        // Super Admin. See screens/auth/login_screen.dart.
        home: const LoginScreen(),
      ),
    );
  }
}
