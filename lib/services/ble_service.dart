import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ble_protocol.dart';

/// App-level connection states.
enum BleConnectionState {
  disconnected,
  connecting,
  connected,
  disconnecting,

  /// A connection attempt (or the automatic reconnect loop) gave up.
  /// See [BleService.lastFailure] for why.
  failed,
}

/// Why the last connection attempt failed.
enum BleFailure {
  none,
  bluetoothOff,
  timeout,
  connectionLost,
  retriesExhausted,
  notACalmWatch,
  unknown,
}

/// Simplified view of the phone's Bluetooth radio / permission status.
enum BleAdapterState {
  unknown,
  ready,
  poweredOff,
  unauthorized,
  locationServicesDisabled,
  unsupported,
}

enum BlePermissionResult { granted, denied, permanentlyDenied }

/// Singleton wrapper around [FlutterReactiveBle].
///
/// Hardware only — no Firebase and no widgets in here. Handles
/// permissions, adapter status, scanning, connecting (with timeout),
/// connection confirmation, auto-reconnect with exponential backoff,
/// and local persistence of the paired device (scoped per signed-in
/// user via [setStorageScope]).
class BleService {
  BleService._();
  static final instance = BleService._();

  /// BLE via flutter_reactive_ble only exists on Android and iOS.
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  late final FlutterReactiveBle _ble = FlutterReactiveBle();

  // ── Permissions ───────────────────────────────────────────────────────

  /// Requests what scanning/connecting needs. Android 12+ uses
  /// BLUETOOTH_SCAN/CONNECT; older Android needs location instead.
  /// The actual arbiter is the adapter status (see [adapterState]).
  Future<BlePermissionResult> requestPermissions() async {
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();

    bool ok(PermissionStatus? s) => s != null && (s.isGranted || s.isLimited);
    final scan = statuses[Permission.bluetoothScan];
    final connect = statuses[Permission.bluetoothConnect];
    final loc = statuses[Permission.locationWhenInUse];

    if ((ok(scan) && ok(connect)) || ok(loc)) return BlePermissionResult.granted;
    if ((scan?.isPermanentlyDenied ?? false) ||
        (connect?.isPermanentlyDenied ?? false) ||
        (loc?.isPermanentlyDenied ?? false)) {
      return BlePermissionResult.permanentlyDenied;
    }
    return BlePermissionResult.denied;
  }

  Future<bool> hasPermissions() async {
    final scan = await Permission.bluetoothScan.isGranted;
    final connect = await Permission.bluetoothConnect.isGranted;
    final loc = await Permission.locationWhenInUse.isGranted;
    return (scan && connect) || loc;
  }

  Future<bool> openSettings() => openAppSettings();

  // ── Adapter (Bluetooth on/off, location services) ─────────────────────

  StreamSubscription<BleStatus>? _adapterSub;
  BleAdapterState _adapterState = BleAdapterState.unknown;
  BleAdapterState get adapterState => _adapterState;
  final _adapterController = StreamController<BleAdapterState>.broadcast();
  Stream<BleAdapterState> get adapterStateStream => _adapterController.stream;

  void startAdapterMonitor() {
    if (!isSupported || _adapterSub != null) return;
    _adapterSub = _ble.statusStream.listen(_onAdapterStatus, onError: (Object _) {});
  }

  /// Current adapter state, waiting briefly for the first real value.
  Future<BleAdapterState> waitForAdapterState() async {
    startAdapterMonitor();
    if (_adapterState != BleAdapterState.unknown) return _adapterState;
    try {
      return await adapterStateStream
          .firstWhere((s) => s != BleAdapterState.unknown)
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      return _adapterState;
    }
  }

  void _onAdapterStatus(BleStatus status) {
    final BleAdapterState mapped;
    if (status == BleStatus.ready) {
      mapped = BleAdapterState.ready;
    } else if (status == BleStatus.poweredOff) {
      mapped = BleAdapterState.poweredOff;
    } else if (status == BleStatus.unauthorized) {
      mapped = BleAdapterState.unauthorized;
    } else if (status == BleStatus.locationServicesDisabled) {
      mapped = BleAdapterState.locationServicesDisabled;
    } else if (status == BleStatus.unsupported) {
      mapped = BleAdapterState.unsupported;
    } else {
      mapped = BleAdapterState.unknown;
    }

    final previous = _adapterState;
    _adapterState = mapped;
    _adapterController.add(mapped);

    final target = _connectedDeviceId;
    if (target == null || !_autoReconnectEnabled) return;

    if (mapped == BleAdapterState.poweredOff) {
      // Retrying with the radio off would only burn attempts.
      _cancelConnection(clearDeviceId: false);
      _fail(BleFailure.bluetoothOff);
    } else if (mapped == BleAdapterState.ready &&
        previous != BleAdapterState.ready &&
        _lastConnectionState != BleConnectionState.connected &&
        _lastConnectionState != BleConnectionState.connecting) {
      // Bluetooth came back — reconnect automatically.
      connectToDevice(target);
    }
  }

  // ── Scan ──────────────────────────────────────────────────────────────

  StreamSubscription<DiscoveredDevice>? _scanSub;
  Timer? _scanTimer;
  final _discoveredDevices = <String, DiscoveredDevice>{};
  final _devicesController =
      StreamController<List<DiscoveredDevice>>.broadcast();
  final _scanningController = StreamController<bool>.broadcast();

  /// Stream of discovered CalmWatch devices, updated during an active scan.
  Stream<List<DiscoveredDevice>> get discoveredDevices =>
      _devicesController.stream;

  /// Emits true when a scan starts and false when it ends (including the
  /// automatic stop after [scanTimeout]).
  Stream<bool> get scanning => _scanningController.stream;

  bool _isScanning = false;
  bool get isScanning => _isScanning;

  /// Start scanning for devices advertising the CalmWatch service/name.
  void startScan() {
    if (_isScanning) return;
    _isScanning = true;
    _scanningController.add(true);
    _discoveredDevices.clear();
    _devicesController.add(const <DiscoveredDevice>[]);

    _scanSub = _ble
        .scanForDevices(
      withServices: const [],
      scanMode: ScanMode.lowLatency,
    )
        .listen(
      (device) {
        final name = device.name;
        final hasService = device.serviceUuids.contains(calmWatchServiceUuid);
        if ((name.isNotEmpty && name.startsWith(deviceNamePrefix)) ||
            hasService) {
          _discoveredDevices[device.id] = device;
          _devicesController.add(_discoveredDevices.values.toList());
        }
      },
      onError: (Object e) {
        _devicesController.addError(e);
        stopScan();
      },
    );

    _scanTimer?.cancel();
    _scanTimer = Timer(scanTimeout, stopScan);
  }

  /// Looks for a watch by its stable advertised name and returns this
  /// phone's BLE id, which may differ from the id saved by another phone.
  Future<String?> findDeviceByName(String name,
      {Duration timeout = const Duration(seconds: 4)}) async {
    if (!isSupported || _isScanning) return null;
    if (!await hasPermissions()) return null;
    if (await waitForAdapterState() != BleAdapterState.ready) return null;

    final completer = Completer<String?>();
    final subscription = _ble
        .scanForDevices(withServices: const [], scanMode: ScanMode.lowLatency)
        .listen(
      (device) {
        if (device.name == name && !completer.isCompleted) {
          completer.complete(device.id);
        }
      },
      onError: (Object _) {
        if (!completer.isCompleted) completer.complete(null);
      },
    );
    final timer = Timer(timeout, () {
      if (!completer.isCompleted) completer.complete(null);
    });
    final id = await completer.future;
    timer.cancel();
    await subscription.cancel();
    return id;
  }

  void stopScan() {
    _scanTimer?.cancel();
    _scanTimer = null;
    _scanSub?.cancel();
    _scanSub = null;
    if (_isScanning) {
      _isScanning = false;
      _scanningController.add(false);
    }
  }

  // ── Connection ────────────────────────────────────────────────────────

  StreamSubscription<ConnectionStateUpdate>? _connectionSub;
  StreamSubscription<List<int>>? _statusNotifySub;
  StreamSubscription<List<int>>? _vitalsNotifySub;
  StreamSubscription<List<int>>? _styleNotifySub;
  StreamSubscription<List<int>>? _controlsNotifySub;

  /// The device we *want* to be connected to (kept while reconnecting).
  String? _connectedDeviceId;
  String? get connectedDeviceId => _connectedDeviceId;

  final _connectionStateController =
      StreamController<BleConnectionState>.broadcast();
  Stream<BleConnectionState> get connectionState =>
      _connectionStateController.stream;

  final _watchStatusController =
      StreamController<WatchStatusPayload>.broadcast();
  Stream<WatchStatusPayload> get watchStatus => _watchStatusController.stream;

  final _watchStyleController = StreamController<WatchStyle>.broadcast();

  /// The watch's current look (theme, clock design…). Emits once after
  /// connecting and again whenever the watch confirms a change. Stays silent
  /// for older firmware without the style characteristic.
  Stream<WatchStyle> get watchStyle => _watchStyleController.stream;

  final _watchControlsController = StreamController<WatchControls>.broadcast();

  /// The watch's hardware / display options. Emits once after connecting and
  /// whenever the watch confirms a change; silent on older firmware.
  Stream<WatchControls> get watchControls => _watchControlsController.stream;

  final _watchVitalsController =
      StreamController<WatchVitalsPayload>.broadcast();

  /// Live vitals streamed by watches running protocol v1.1+. Stays silent
  /// for an older watch that doesn't expose the vitals characteristic.
  Stream<WatchVitalsPayload> get watchVitals => _watchVitalsController.stream;

  BleConnectionState _lastConnectionState = BleConnectionState.disconnected;
  BleConnectionState get lastConnectionState => _lastConnectionState;

  BleFailure _lastFailure = BleFailure.none;
  BleFailure get lastFailure => _lastFailure;

  bool _reconnecting = false;

  /// True while the automatic reconnect loop is active.
  bool get isReconnecting => _reconnecting;

  bool _autoReconnectEnabled = true;
  bool _sessionConnected = false;

  /// Turn the automatic reconnect loop on/off for the current device.
  /// First-time pairing starts with it off (fail fast), and the caller
  /// turns it on once the connection is confirmed.
  void setAutoReconnect(bool enabled) => _autoReconnectEnabled = enabled;

  void _setState(BleConnectionState s) {
    _lastConnectionState = s;
    _connectionStateController.add(s);
  }

  void _fail(BleFailure reason) {
    _lastFailure = reason;
    _reconnecting = false;
    _setState(BleConnectionState.failed);
  }

  /// Connect to a device by ID. Emits state changes on [connectionState].
  ///
  /// With [autoReconnect] true (the default) an unexpected drop starts the
  /// backoff loop; with false, the first failure is reported straight away
  /// (used while pairing a new watch).
  void connectToDevice(String deviceId,
      {bool isReconnect = false, bool autoReconnect = true}) {
    _cancelConnection(clearDeviceId: false);
    _connectedDeviceId = deviceId;
    if (!isReconnect) {
      _reconnectAttempts = 0;
      _reconnecting = false;
      _autoReconnectEnabled = autoReconnect;
    }
    _lastFailure = BleFailure.none;
    _sessionConnected = false;
    _setState(BleConnectionState.connecting);

    if (!isSupported) {
      _fail(BleFailure.unknown);
      return;
    }
    if (_adapterState == BleAdapterState.poweredOff) {
      _fail(BleFailure.bluetoothOff);
      return;
    }

    _connectionSub = _ble
        .connectToDevice(id: deviceId, connectionTimeout: connectTimeout)
        .listen(
      (update) {
        final state = _mapConnectionStatus(update.connectionState);
        if (state == BleConnectionState.connected) {
          _sessionConnected = true;
          _reconnectAttempts = 0;
          _reconnecting = false;
          _lastFailure = BleFailure.none;
          _verifyCompleter = Completer<bool>();
          _setState(BleConnectionState.connected);
          _subscribeToWatchStatus(deviceId);
          _subscribeToVitals(deviceId);
          _subscribeToStyle(deviceId);
          _subscribeToControls(deviceId);
        } else if (state == BleConnectionState.disconnected) {
          _handleDisconnected(deviceId);
        } else {
          _setState(state);
        }
      },
      onError: (Object e) => _handleDisconnected(deviceId),
    );
  }

  void _handleDisconnected(String deviceId) {
    if (_connectedDeviceId != deviceId) return;
    final wasConnected = _sessionConnected;
    _sessionConnected = false;
    _statusNotifySub?.cancel();
    _statusNotifySub = null;
    _vitalsNotifySub?.cancel();
    _vitalsNotifySub = null;
    _styleNotifySub?.cancel();
    _styleNotifySub = null;
    _controlsNotifySub?.cancel();
    _controlsNotifySub = null;
    _completeVerify(false);

    final reason = wasConnected ? BleFailure.connectionLost : BleFailure.timeout;
    if (!_autoReconnectEnabled) {
      _fail(reason);
      return;
    }
    _lastFailure = reason;
    _setState(BleConnectionState.disconnected);
    _attemptReconnect(deviceId);
  }

  void _cancelConnection({bool clearDeviceId = true}) {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _connectionSub?.cancel();
    _connectionSub = null;
    _statusNotifySub?.cancel();
    _statusNotifySub = null;
    _vitalsNotifySub?.cancel();
    _vitalsNotifySub = null;
    _styleNotifySub?.cancel();
    _styleNotifySub = null;
    _controlsNotifySub?.cancel();
    _controlsNotifySub = null;
    _completeVerify(false);
    if (clearDeviceId) _connectedDeviceId = null;
    _lastConnectionState = BleConnectionState.disconnected;
  }

  /// Disconnect and stop auto-reconnecting. Does not forget the device ID.
  void disconnect() {
    _autoReconnectEnabled = false;
    _reconnecting = false;
    _cancelConnection();
    _lastFailure = BleFailure.none;
    _setState(BleConnectionState.disconnected);
  }

  /// Drop the current connection and report [reason] as a failure
  /// (e.g. the device turned out not to be a CalmWatch).
  void abort(BleFailure reason) {
    _autoReconnectEnabled = false;
    _cancelConnection();
    _fail(reason);
  }

  // ── Connection confirmation ───────────────────────────────────────────

  Completer<bool>? _verifyCompleter;
  Timer? _verifyTimer;

  /// Resolves true once the watch's status characteristic is live (first
  /// notification, or subscribed with no error for a short grace period);
  /// false if the subscription errors or the link drops.
  Future<bool> confirmConnection() {
    final c = _verifyCompleter;
    if (c == null || _lastConnectionState != BleConnectionState.connected) {
      return Future.value(false);
    }
    return c.future.timeout(const Duration(seconds: 8), onTimeout: () => false);
  }

  void _completeVerify(bool ok) {
    _verifyTimer?.cancel();
    _verifyTimer = null;
    final c = _verifyCompleter;
    if (c != null && !c.isCompleted) c.complete(ok);
  }

  // ── Status Notifications ──────────────────────────────────────────────

  void _subscribeToWatchStatus(String deviceId) {
    final characteristic = QualifiedCharacteristic(
      serviceId: calmWatchServiceUuid,
      characteristicId: watchStatusCharUuid,
      deviceId: deviceId,
    );

    _statusNotifySub?.cancel();
    _statusNotifySub = _ble.subscribeToCharacteristic(characteristic).listen(
      (bytes) {
        if (bytes.length >= 3) {
          final status = WatchStatusPayload.fromBytes(bytes);
          _watchStatusController.add(status);
          _completeVerify(true);
          _checkAck(status);
        }
      },
      onError: (Object e) {
        // Missing service/characteristic → not a CalmWatch. Later
        // transient errors are ignored (verification already settled).
        _completeVerify(false);
      },
    );
    _verifyTimer?.cancel();
    _verifyTimer = Timer(const Duration(seconds: 2), () => _completeVerify(true));
  }

  /// v1.1: subscribe to live vitals. Failure is expected and harmless on a
  /// v1.0 watch (no such characteristic), so errors are swallowed.
  void _subscribeToVitals(String deviceId) {
    final characteristic = QualifiedCharacteristic(
      serviceId: calmWatchServiceUuid,
      characteristicId: watchVitalsCharUuid,
      deviceId: deviceId,
    );

    _vitalsNotifySub?.cancel();
    _vitalsNotifySub = _ble.subscribeToCharacteristic(characteristic).listen(
      (bytes) {
        final vitals = WatchVitalsPayload.tryParse(bytes);
        if (vitals != null) _watchVitalsController.add(vitals);
      },
      onError: (Object _) {},
    );
  }

  /// Subscribes to the watch-style characteristic and reads it once, so the
  /// app knows the current look straight away. Errors are expected (and
  /// harmless) on firmware that doesn't have it.
  void _subscribeToStyle(String deviceId) {
    final characteristic = QualifiedCharacteristic(
      serviceId: calmWatchServiceUuid,
      characteristicId: watchStyleCharUuid,
      deviceId: deviceId,
    );

    _styleNotifySub?.cancel();
    _styleNotifySub = _ble.subscribeToCharacteristic(characteristic).listen(
      (bytes) {
        final style = WatchStyle.tryParse(bytes);
        if (style != null) _watchStyleController.add(style);
      },
      onError: (Object _) {},
    );
    _readStyleOnce(characteristic);
  }

  Future<void> _readStyleOnce(QualifiedCharacteristic characteristic) async {
    try {
      final bytes = await _ble.readCharacteristic(characteristic);
      final style = WatchStyle.tryParse(bytes);
      if (style != null) _watchStyleController.add(style);
    } catch (_) {}
  }

  /// Sends a new look to the watch. True once the write went through; the
  /// watch then confirms by notifying the style it actually applied.
  Future<bool> writeWatchStyle(WatchStyle style) async {
    if (_connectedDeviceId == null ||
        _lastConnectionState != BleConnectionState.connected) {
      return false;
    }
    final characteristic = QualifiedCharacteristic(
      serviceId: calmWatchServiceUuid,
      characteristicId: watchStyleCharUuid,
      deviceId: _connectedDeviceId!,
    );
    try {
      await _ble.writeCharacteristicWithResponse(
        characteristic,
        value: style.encode(),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  void _subscribeToControls(String deviceId) {
    final characteristic = QualifiedCharacteristic(
      serviceId: calmWatchServiceUuid,
      characteristicId: watchControlsCharUuid,
      deviceId: deviceId,
    );

    _controlsNotifySub?.cancel();
    _controlsNotifySub = _ble.subscribeToCharacteristic(characteristic).listen(
      (bytes) {
        final controls = WatchControls.tryParse(bytes);
        if (controls != null) _watchControlsController.add(controls);
      },
      onError: (Object _) {},
    );
    _readControlsOnce(characteristic);
  }

  Future<void> _readControlsOnce(QualifiedCharacteristic characteristic) async {
    try {
      final bytes = await _ble.readCharacteristic(characteristic);
      final controls = WatchControls.tryParse(bytes);
      if (controls != null) _watchControlsController.add(controls);
    } catch (_) {}
  }

  /// Sends new hardware / display options. True once the write went through;
  /// the watch then confirms by notifying what it applied.
  Future<bool> writeWatchControls(WatchControls controls) async {
    if (_connectedDeviceId == null ||
        _lastConnectionState != BleConnectionState.connected) {
      return false;
    }
    final characteristic = QualifiedCharacteristic(
      serviceId: calmWatchServiceUuid,
      characteristicId: watchControlsCharUuid,
      deviceId: _connectedDeviceId!,
    );
    try {
      await _ble.writeCharacteristicWithResponse(characteristic,
          value: controls.encode());
      return true;
    } catch (_) {
      return false;
    }
  }

  /// One-shot watch actions: 1 test vibration, 2 test light, 3 wake screen.
  Future<bool> sendWatchAction(int action) async {
    if (_connectedDeviceId == null ||
        _lastConnectionState != BleConnectionState.connected) {
      return false;
    }
    final characteristic = QualifiedCharacteristic(
      serviceId: calmWatchServiceUuid,
      characteristicId: watchActionCharUuid,
      deviceId: _connectedDeviceId!,
    );
    try {
      await _ble.writeCharacteristicWithResponse(characteristic, value: [action]);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── Screen Commands ───────────────────────────────────────────────────

  Completer<bool>? _ackCompleter;
  WatchScreen? _pendingScreen;

  /// Write a screen command to the watch. Returns `true` if the watch
  /// ACKs within [commandAckTimeout], `false` on timeout or error.
  Future<bool> sendScreenCommand(WatchScreen screen) async {
    if (_connectedDeviceId == null ||
        _lastConnectionState != BleConnectionState.connected) {
      return false;
    }

    final characteristic = QualifiedCharacteristic(
      serviceId: calmWatchServiceUuid,
      characteristicId: screenCommandCharUuid,
      deviceId: _connectedDeviceId!,
    );

    _ackCompleter = Completer<bool>();
    _pendingScreen = screen;

    try {
      await _ble.writeCharacteristicWithResponse(
        characteristic,
        value: [screen.code],
      );
    } catch (_) {
      _ackCompleter = null;
      _pendingScreen = null;
      return false;
    }

    final acked = await _ackCompleter!.future
        .timeout(commandAckTimeout, onTimeout: () => false);
    _ackCompleter = null;
    _pendingScreen = null;
    return acked;
  }

  void _checkAck(WatchStatusPayload status) {
    if (_ackCompleter != null &&
        !_ackCompleter!.isCompleted &&
        _pendingScreen != null &&
        status.activeScreen == _pendingScreen) {
      _ackCompleter!.complete(true);
    }
  }

  // ── Auto-Reconnect ───────────────────────────────────────────────────

  int _reconnectAttempts = 0;
  Timer? _reconnectTimer;

  void _attemptReconnect(String deviceId) {
    if (_connectedDeviceId != deviceId) return;
    if (_reconnectAttempts >= maxReconnectAttempts) {
      // Per the protocol spec: stop looping and surface it to the user.
      _fail(BleFailure.retriesExhausted);
      return;
    }
    _reconnectAttempts++;
    _reconnecting = true;

    final delay = Duration(
      seconds: min(30, pow(2, _reconnectAttempts - 1).toInt()),
    );

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      if (_connectedDeviceId == deviceId && _autoReconnectEnabled) {
        connectToDevice(deviceId, isReconnect: true);
      }
    });
  }

  // ── Persistence (scoped to the signed-in user) ────────────────────────

  static const _pairedDeviceKey = 'calmwatch_paired_device_id';
  static const _pairedDeviceNameKey = 'calmwatch_paired_device_name';

  String? _scope;

  /// Set to the Firebase uid on sign-in and null on sign-out, so two
  /// accounts on one phone never share a paired watch.
  void setStorageScope(String? uid) => _scope = uid;

  String? _key(String base) => _scope == null ? null : '$base:$_scope';

  Future<void> savePairedDevice(String deviceId, String deviceName) async {
    final idKey = _key(_pairedDeviceKey);
    final nameKey = _key(_pairedDeviceNameKey);
    if (idKey == null || nameKey == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(idKey, deviceId);
    await prefs.setString(nameKey, deviceName);
  }

  Future<String?> loadPairedDeviceId() async {
    final key = _key(_pairedDeviceKey);
    if (key == null) return null;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  Future<String?> loadPairedDeviceName() async {
    final key = _key(_pairedDeviceNameKey);
    if (key == null) return null;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  Future<void> forgetPairedDevice() async {
    final idKey = _key(_pairedDeviceKey);
    final nameKey = _key(_pairedDeviceNameKey);
    final prefs = await SharedPreferences.getInstance();
    if (idKey != null) await prefs.remove(idKey);
    if (nameKey != null) await prefs.remove(nameKey);
  }

  /// One-time migration: adopts (and removes) the old un-scoped device
  /// saved by earlier versions of the app.
  Future<({String id, String name})?> takeLegacyPairedDevice() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_pairedDeviceKey);
    if (id == null) return null;
    final name = prefs.getString(_pairedDeviceNameKey) ?? 'CalmWatch';
    await prefs.remove(_pairedDeviceKey);
    await prefs.remove(_pairedDeviceNameKey);
    return (id: id, name: name);
  }

  // ── Helpers ───────────────────────────────────────────────────────────

  BleConnectionState _mapConnectionStatus(DeviceConnectionState state) {
    switch (state) {
      case DeviceConnectionState.connected:
        return BleConnectionState.connected;
      case DeviceConnectionState.connecting:
        return BleConnectionState.connecting;
      case DeviceConnectionState.disconnecting:
        return BleConnectionState.disconnecting;
      case DeviceConnectionState.disconnected:
        return BleConnectionState.disconnected;
    }
  }

  void dispose() {
    stopScan();
    _adapterSub?.cancel();
    _cancelConnection();
    _devicesController.close();
    _scanningController.close();
    _adapterController.close();
    _connectionStateController.close();
    _watchStatusController.close();
    _watchVitalsController.close();
    _watchStyleController.close();
    _watchControlsController.close();
  }
}
