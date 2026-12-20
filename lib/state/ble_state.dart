import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import '../services/ble_protocol.dart';
import '../services/ble_service.dart';
import '../services/device_pairing_repository.dart';

/// Scan-phase state for the pairing screen.
enum BleScanState { idle, requesting, scanning, permissionDenied }

/// Why the setup flow can't proceed right now (drives the messages and
/// action buttons on the pairing screen).
enum BleSetupIssue {
  none,
  permissionDenied,
  permissionBlocked, // "Don't ask again" — must be fixed in system settings
  bluetoothOff,
  locationOff,
  unsupported,
  noDevicesFound,
  scanError,
}

/// ChangeNotifier that drives both the pairing flow and the ongoing BLE
/// connection state displayed across the app.
///
/// The paired watch is tied to the signed-in Firebase user:
/// [attachUser] loads it from `users/{uid}` (falling back to a local
/// per-user cache) and reconnects; [detachUser] disconnects on sign-out.
class BleState extends ChangeNotifier {
  BleState({DevicePairingRepository? pairing})
      : _pairing = pairing ?? DevicePairingRepository();

  final BleService _ble = BleService.instance;
  final DevicePairingRepository _pairing;

  // ── Signed-in user ────────────────────────────────────────────────────

  String? _uid;
  bool _deviceLoaded = false;

  /// True once the signed-in user's saved watch (if any) has been looked up.
  bool get deviceLoaded => _deviceLoaded;

  String? _syncWarning;

  /// Set when the watch couldn't be saved to / removed from the account.
  String? get syncWarning => _syncWarning;

  // ── Scan ──────────────────────────────────────────────────────────────

  BleScanState _scanState = BleScanState.idle;
  BleScanState get scanState => _scanState;

  BleSetupIssue _setupIssue = BleSetupIssue.none;
  BleSetupIssue get setupIssue => _setupIssue;

  List<DiscoveredDevice> _discovered = [];
  List<DiscoveredDevice> get discoveredDevices => _discovered;

  StreamSubscription<List<DiscoveredDevice>>? _scanSub;
  StreamSubscription<bool>? _scanningSub;

  // ── Connection ────────────────────────────────────────────────────────

  BleConnectionState _connectionState = BleConnectionState.disconnected;
  BleConnectionState get connectionState => _connectionState;

  String? _connectionError;
  String? get connectionError => _connectionError;

  bool get autoReconnecting =>
      _ble.isReconnecting && _connectionState != BleConnectionState.failed;

  BleFailure get failure => _ble.lastFailure;
  BleAdapterState get adapterState => _ble.adapterState;

  StreamSubscription<BleConnectionState>? _connSub;
  StreamSubscription<WatchStatusPayload>? _statusSub;
  StreamSubscription<BleAdapterState>? _adapterSub;

  // A device the user just picked but that isn't confirmed/saved yet.
  String? _pendingId;
  String? _pendingName;
  bool _verifying = false;
  bool _justPaired = false;

  bool get isVerifying => _verifying;
  bool get isBusy => _connectionState == BleConnectionState.connecting || _verifying;

  /// True right after a new watch was confirmed and saved.
  bool get justPaired => _justPaired;
  String? get connectingDeviceName => _pendingName ?? _pairedDeviceName;

  // ── Paired device ─────────────────────────────────────────────────────

  String? _pairedDeviceId;
  String? get pairedDeviceId => _pairedDeviceId;

  String? _pairedDeviceName;
  String? get pairedDeviceName => _pairedDeviceName;

  bool get isPaired => _pairedDeviceId != null;

  // ── Watch state ───────────────────────────────────────────────────────

  WatchScreen _activeScreen = WatchScreen.statusHome;
  WatchScreen get activeScreen => _activeScreen;

  WatchScreen? _pendingScreen;
  WatchScreen? get pendingScreen => _pendingScreen;

  // ── Watch style (theme / clock design) ────────────────────────────────

  WatchStyle? _watchStyle;

  /// The look currently on the watch; null until the watch has reported it
  /// (and for older firmware that doesn't support styles).
  WatchStyle? get watchStyle => _watchStyle;
  StreamSubscription<WatchStyle>? _styleSub;

  WatchControls? _watchControls;

  /// The hardware / display options currently on the watch; null until it
  /// has reported them (and for firmware that doesn't support them).
  WatchControls? get watchControls => _watchControls;
  StreamSubscription<WatchControls>? _controlsSub;

  /// Sends new options to the watch; the local copy updates at once and is
  /// rolled back if the write fails.
  Future<bool> updateWatchControls(WatchControls controls) async {
    if (_connectionState != BleConnectionState.connected) return false;
    final previous = _watchControls;
    _watchControls = controls;
    notifyListeners();
    final ok = await _ble.writeWatchControls(controls);
    if (!ok) {
      _watchControls = previous;
      notifyListeners();
    }
    return ok;
  }

  /// Test vibration (1), test light (2) or wake the screen (3).
  Future<bool> sendWatchAction(int action) => _ble.sendWatchAction(action);

  /// Sends a new look to the watch. The local copy updates at once so the UI
  /// feels instant; if the write fails it is rolled back.
  Future<bool> updateWatchStyle(WatchStyle style) async {
    if (_connectionState != BleConnectionState.connected) return false;
    final previous = _watchStyle;
    _watchStyle = style;
    notifyListeners();
    final ok = await _ble.writeWatchStyle(style);
    if (!ok) {
      _watchStyle = previous;
      notifyListeners();
    }
    return ok;
  }

  WatchScreen? _manualOverride;
  WatchScreen? get manualOverride => _manualOverride;

  bool _autoAlertActive = false;
  bool get autoAlertActive => _autoAlertActive;

  int _batteryLevel = 0;
  int get batteryLevel => _batteryLevel;

  bool _isCharging = false;
  bool get isCharging => _isCharging;

  bool _sensorsOk = true;
  bool get sensorsOk => _sensorsOk;

  String? _lastCommandError;
  String? get lastCommandError => _lastCommandError;

  // ── Human-readable status ─────────────────────────────────────────────

  /// Short label: Connected / Connecting… / Reconnecting… / Disconnected /
  /// Connection failed.
  String get statusLabel {
    switch (_connectionState) {
      case BleConnectionState.connected:
        return 'Connected';
      case BleConnectionState.connecting:
        return autoReconnecting ? 'Reconnecting…' : 'Connecting…';
      case BleConnectionState.disconnecting:
        return 'Disconnecting…';
      case BleConnectionState.failed:
        return 'Connection failed';
      case BleConnectionState.disconnected:
        return autoReconnecting ? 'Reconnecting…' : 'Disconnected';
    }
  }

  /// A full sentence explaining the current connection state.
  String get connectionMessage {
    final name = _pairedDeviceName ?? 'your CalmWatch';
    switch (_connectionState) {
      case BleConnectionState.connected:
        return '$name is connected.';
      case BleConnectionState.connecting:
        return autoReconnecting
            ? 'Trying to reach $name again…'
            : 'Connecting to ${connectingDeviceName ?? 'CalmWatch'}…';
      case BleConnectionState.disconnecting:
        return 'Disconnecting…';
      case BleConnectionState.failed:
        return failureMessage;
      case BleConnectionState.disconnected:
        if (!isPaired) return 'No watch is set up yet.';
        return autoReconnecting
            ? 'The connection to $name was lost. Reconnecting automatically…'
            : '$name isn\'t connected.';
    }
  }

  String get failureMessage {
    final name = _pairedDeviceName ?? connectingDeviceName ?? 'the watch';
    switch (failure) {
      case BleFailure.bluetoothOff:
        return 'Bluetooth is turned off. Turn it on and we\'ll reconnect automatically.';
      case BleFailure.timeout:
        return 'Couldn\'t reach $name — the connection timed out. Make sure the '
            'watch is powered on and within a few metres.';
      case BleFailure.connectionLost:
        return 'The connection to $name was lost.';
      case BleFailure.retriesExhausted:
        return 'Couldn\'t reconnect to $name after several tries. Check that it\'s '
            'on and nearby, then tap Retry.';
      case BleFailure.notACalmWatch:
        return 'That device didn\'t respond like a CalmWatch. Pick another device '
            'or try again.';
      case BleFailure.none:
      case BleFailure.unknown:
        return 'Couldn\'t connect to $name. Please try again.';
    }
  }

  // ── Lifecycle ─────────────────────────────────────────────────────────

  /// Call once from `main.dart`. Only starts listening — the saved watch
  /// belongs to a user, so connecting happens in [attachUser].
  Future<void> init() async {
    _ble.startAdapterMonitor();
    _connSub = _ble.connectionState.listen(_onConnectionChanged);
    _statusSub = _ble.watchStatus.listen(_onWatchStatus);
    _styleSub = _ble.watchStyle.listen((style) {
      _watchStyle = style;
      notifyListeners();
    });
    _controlsSub = _ble.watchControls.listen((controls) {
      _watchControls = controls;
      notifyListeners();
    });
    _adapterSub = _ble.adapterStateStream.listen((_) => notifyListeners());
  }

  /// Called right after sign-in / sign-up. Loads this user's saved watch
  /// from Firestore (or the local per-user cache if offline) and
  /// reconnects to it automatically.
  Future<void> attachUser(String uid) async {
    _uid = uid;
    _deviceLoaded = false;
    _ble.setStorageScope(uid);
    notifyListeners();

    PairedDevice? cloud;
    var cloudOk = true;
    try {
      cloud = await _pairing.load(uid).timeout(const Duration(seconds: 8));
    } catch (_) {
      cloudOk = false;
    }
    if (_uid != uid) return; // signed out while loading

    String? id = cloud?.id;
    String? name = cloud?.name;

    if (id != null) {
      await _ble.savePairedDevice(id, name ?? 'CalmWatch'); // refresh cache
    } else if (!cloudOk) {
      // Firestore was unreachable. Use the most recent per-user local cache
      // as a last-resort offline fallback, but do not override a real
      // database value with stale local state during normal online use.
      id = await _ble.loadPairedDeviceId();
      name = await _ble.loadPairedDeviceName();
      if (id == null) {
        final legacy = await _ble.takeLegacyPairedDevice();
        if (legacy != null) {
          id = legacy.id;
          name = legacy.name;
          await _ble.savePairedDevice(id, name);
        }
      }
      if (id != null) {
        _pairing.save(uid, id: id, name: name ?? 'CalmWatch').catchError((Object _) {});
      }
    }
    if (_uid != uid) return;

    _pairedDeviceId = id;
    _pairedDeviceName = name;
    _deviceLoaded = true;
    notifyListeners();

    if (id != null) {
      _connectToSaved(uid);
    }
  }

  /// Resolve the saved watch name to a BLE id on this phone. Platform BLE
  /// ids can differ between phones, while the advertised watch name is stable.
  Future<void> _connectToSaved(String uid) async {
    final savedId = _pairedDeviceId;
    final name = _pairedDeviceName;
    if (savedId == null) return;

    _connectionState = BleConnectionState.connecting;
    notifyListeners();

    var targetId = savedId;
    if (name != null && name.startsWith(deviceNamePrefix)) {
      final foundId = await _ble.findDeviceByName(name);
      if (_uid != uid || _pairedDeviceId != savedId) return;
      if (foundId != null && foundId != savedId) {
        targetId = foundId;
        _pairedDeviceId = foundId;
        await _ble.savePairedDevice(foundId, name);
        _pairing.updateId(uid, foundId).catchError((Object _) {});
      }
    }
    if (_uid != uid) return;
    _ble.connectToDevice(targetId);
  }

  /// Called on sign-out. Disconnects and clears everything user-specific
  /// from memory (the saved watch stays on the account).
  void detachUser() {
    _uid = null;
    _deviceLoaded = false;
    stopScan();
    _ble.disconnect();
    _ble.setStorageScope(null);
    _pairedDeviceId = null;
    _pairedDeviceName = null;
    _pendingId = null;
    _pendingName = null;
    _verifying = false;
    _justPaired = false;
    _syncWarning = null;
    _connectionError = null;
    _setupIssue = BleSetupIssue.none;
    _connectionState = BleConnectionState.disconnected;
    notifyListeners();
  }

  /// Reset the reconnect counter and try the saved watch again.
  Future<void> reconnect() async {
    final uid = _uid;
    if (_pairedDeviceId == null || uid == null) return;
    _connectionError = null;
    _pendingId = null;
    await _connectToSaved(uid);
  }

  // ── Permissions ───────────────────────────────────────────────────────

  Future<bool> hasPermissions() => _ble.hasPermissions();

  Future<bool> openSettings() => _ble.openSettings();

  Future<bool> requestPermissions() async {
    _scanState = BleScanState.requesting;
    _setupIssue = BleSetupIssue.none;
    notifyListeners();

    final result = await _ble.requestPermissions();
    if (result == BlePermissionResult.granted) {
      _scanState = BleScanState.idle;
      notifyListeners();
      return true;
    }
    _scanState = BleScanState.permissionDenied;
    _setupIssue = result == BlePermissionResult.permanentlyDenied
        ? BleSetupIssue.permissionBlocked
        : BleSetupIssue.permissionDenied;
    notifyListeners();
    return false;
  }

  // ── Scanning ──────────────────────────────────────────────────────────

  Future<void> startScan() async {
    _connectionError = null;
    _justPaired = false;
    _setupIssue = BleSetupIssue.none;

    if (!BleService.isSupported) {
      _scanState = BleScanState.idle;
      _setupIssue = BleSetupIssue.unsupported;
      notifyListeners();
      return;
    }

    if (!await requestPermissions()) return;

    final adapter = await _ble.waitForAdapterState();
    BleSetupIssue? blocked;
    if (adapter == BleAdapterState.poweredOff) {
      blocked = BleSetupIssue.bluetoothOff;
    } else if (adapter == BleAdapterState.locationServicesDisabled) {
      blocked = BleSetupIssue.locationOff;
    } else if (adapter == BleAdapterState.unsupported) {
      blocked = BleSetupIssue.unsupported;
    }
    if (blocked != null) {
      _scanState = BleScanState.idle;
      _setupIssue = blocked;
      _connectionError = switch (blocked) {
        BleSetupIssue.bluetoothOff => 'Bluetooth is turned off. Turn it on and try again.',
        BleSetupIssue.locationOff =>
          'Location Services need to be on for Bluetooth scanning to work on this phone.',
        BleSetupIssue.unsupported => 'This device doesn\'t support Bluetooth Low Energy.',
        _ => null,
      };
      notifyListeners();
      return;
    }

    _scanState = BleScanState.scanning;
    _discovered = [];
    notifyListeners();

    _scanSub?.cancel();
    _scanSub = _ble.discoveredDevices.listen(
      (devices) {
        _discovered = devices;
        notifyListeners();
      },
      onError: (Object e) {
        _scanState = BleScanState.idle;
        _setupIssue = BleSetupIssue.scanError;
        _connectionError =
            'Scanning failed. Make sure Bluetooth is on, then try again.';
        notifyListeners();
      },
    );

    _scanningSub?.cancel();
    _scanningSub = _ble.scanning.listen((isScanning) {
      if (!isScanning && _scanState == BleScanState.scanning) {
        _scanState = BleScanState.idle;
        if (_discovered.isEmpty && _setupIssue == BleSetupIssue.none) {
          _setupIssue = BleSetupIssue.noDevicesFound;
        }
        notifyListeners();
      }
    });

    _ble.startScan();
  }

  void stopScan() {
    _ble.stopScan();
    _scanSub?.cancel();
    _scanSub = null;
    _scanningSub?.cancel();
    _scanningSub = null;
    if (_scanState == BleScanState.scanning || _scanState == BleScanState.requesting) {
      _scanState = BleScanState.idle;
    }
    notifyListeners();
  }

  // ── Connect / Disconnect ──────────────────────────────────────────────

  /// Connect to a device the user picked during setup. The device is only
  /// saved (locally and to the Firebase account) once the connection has
  /// been confirmed.
  Future<void> connectToDevice(String deviceId, String deviceName) async {
    stopScan();
    _connectionError = null;
    _justPaired = false;
    _syncWarning = null;
    _setupIssue = BleSetupIssue.none;
    _pendingId = deviceId;
    _pendingName = deviceName;
    _connectionState = BleConnectionState.connecting;
    notifyListeners();

    _ble.connectToDevice(deviceId, autoReconnect: false);
  }

  Future<void> _confirmPairing() async {
    final id = _pendingId;
    final name = _pendingName;
    if (id == null || _verifying) return;
    _verifying = true;
    notifyListeners();

    final ok = await _ble.confirmConnection();
    if (_pendingId != id) return; // cancelled / failed meanwhile
    _verifying = false;

    if (!ok) {
      _pendingId = null;
      _pendingName = null;
      _ble.abort(BleFailure.notACalmWatch);
      return;
    }

    _pairedDeviceId = id;
    _pairedDeviceName = name ?? 'CalmWatch';
    _pendingId = null;
    _pendingName = null;
    _justPaired = true;
    _ble.setAutoReconnect(true); // from now on, drops reconnect automatically
    notifyListeners();

    await _ble.savePairedDevice(id, _pairedDeviceName!);
    final uid = _uid;
    if (uid != null) {
      try {
        await _pairing.save(uid, id: id, name: _pairedDeviceName!);
        _syncWarning = null;
      } catch (_) {
        _syncWarning = 'Your watch is connected, but we couldn\'t save it to your '
            'account yet. We\'ll try again next time you sign in.';
      }
    }
    notifyListeners();
  }

  void disconnect() {
    _pendingId = null;
    _pendingName = null;
    _verifying = false;
    _ble.disconnect();
    _connectionState = BleConnectionState.disconnected;
    notifyListeners();
  }

  /// Forget the watch on this account (local cache + Firestore).
  Future<void> forgetDevice() async {
    disconnect();
    _pairedDeviceId = null;
    _pairedDeviceName = null;
    _justPaired = false;
    await _ble.forgetPairedDevice();
    final uid = _uid;
    if (uid != null) {
      try {
        await _pairing.clear(uid);
        _syncWarning = null;
      } catch (_) {
        _syncWarning = 'The watch was removed on this phone, but we couldn\'t '
            'update your account. Check your connection.';
      }
    }
    notifyListeners();
  }

  // ── Screen Commands ───────────────────────────────────────────────────

  Future<bool> sendScreenCommand(WatchScreen screen) async {
    if (_connectionState != BleConnectionState.connected) {
      _lastCommandError = 'Watch is not connected.';
      notifyListeners();
      return false;
    }

    _pendingScreen = screen;
    _lastCommandError = null;
    notifyListeners();

    final success = await _ble.sendScreenCommand(screen);

    _pendingScreen = null;

    if (success) {
      _activeScreen = screen;
      _manualOverride = screen;
      _lastCommandError = null;
    } else {
      _lastCommandError =
          'Command failed — the watch didn\'t respond. Check connection.';
    }

    notifyListeners();
    return success;
  }

  // ── Internal Callbacks ────────────────────────────────────────────────

  void _onConnectionChanged(BleConnectionState state) {
    _connectionState = state;

    if (state == BleConnectionState.connected) {
      _connectionError = null;
      if (_pendingId != null) _confirmPairing();
    } else if (_pendingId != null &&
        (state == BleConnectionState.failed ||
            state == BleConnectionState.disconnected)) {
      // The attempt to pair a new watch didn't work out.
      _pendingId = null;
      _verifying = false;
    }

    notifyListeners();
  }

  void _onWatchStatus(WatchStatusPayload status) {
    _batteryLevel = status.batteryLevel;
    _isCharging = status.isCharging;
    _sensorsOk = status.sensorsOk;

    if (status.activeScreen != null) {
      _activeScreen = status.activeScreen!;
    }

    final wasAutoAlert = _autoAlertActive;
    _autoAlertActive = status.isAutoAlert;

    if (status.isAutoAlert && !wasAutoAlert) {
      // Watch just fired an auto-alert; _manualOverride is preserved so
      // it can be restored when the alert clears.
    } else if (!status.isAutoAlert && wasAutoAlert) {
      if (_manualOverride != null && _manualOverride != _activeScreen) {
        sendScreenCommand(_manualOverride!);
      }
    }

    notifyListeners();
  }

  @override
  void dispose() {
    _scanSub?.cancel();
    _scanningSub?.cancel();
    _connSub?.cancel();
    _statusSub?.cancel();
    _styleSub?.cancel();
    _controlsSub?.cancel();
    _adapterSub?.cancel();
    super.dispose();
  }
}
