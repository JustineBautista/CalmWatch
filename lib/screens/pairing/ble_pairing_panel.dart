import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../services/ble_service.dart';
import '../../state/app_state.dart';
import '../../state/ble_state.dart';
import '../../theme/app_theme.dart';

/// Reusable BLE scan-and-connect UI, embedded directly in the
/// Dashboard's offline state — pairing or re-pairing a watch never
/// requires leaving the Dashboard tab, so every other tab (History,
/// Alerts, Profile) stays reachable the whole time.
///
/// Flow: request permissions → scan for nearby CalmWatch devices (or
/// auto-reconnect to a previously paired one) → tap a device to
/// connect → brief success state → [onConnected].
class BlePairingPanel extends StatefulWidget {
  /// Called once the connection succeeds and the brief "Connected!"
  /// state has shown. Optional — e.g. the Dashboard doesn't need this,
  /// since it swaps away from this panel automatically once
  /// `DeviceState.connected` flips to true.
  final VoidCallback? onConnected;

  /// Slightly denser layout for embedding inside a card/tab body
  /// rather than a dedicated full screen.
  final bool compact;

  const BlePairingPanel({super.key, this.onConnected, this.compact = false});

  @override
  State<BlePairingPanel> createState() => _BlePairingPanelState();
}

class _BlePairingPanelState extends State<BlePairingPanel>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  bool _scheduledCallback = false;
  BleState? _ble;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    WidgetsBinding.instance.addPostFrameCallback((_) => _autoStart());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ble = context.read<BleState>();
    if (_ble != ble) {
      _ble?.removeListener(_onBleChanged);
      _ble = ble;
      _ble!.addListener(_onBleChanged);
      _onBleChanged();
    }
  }

  Future<void> _autoStart() async {
    if (!mounted) return;
    final ble = context.read<BleState>();
    // Don't restart a scan that's already running, or interrupt an
    // in-progress/completed connection — this panel can be mounted
    // more than once (screen + dashboard) against the same BleState.
    if (!ble.isPaired &&
        ble.scanState != BleScanState.scanning &&
        ble.connectionState != BleConnectionState.connecting &&
        ble.connectionState != BleConnectionState.connected) {
      ble.startScan();
    }
  }

  void _onBleChanged() {
    if (!mounted || _scheduledCallback) return;
    final ble = context.read<BleState>();
    // Wait for the watch to actually confirm the connection (BleState
    // only sets isPaired once that happens), not just the raw BLE link —
    // a device that isn't really a CalmWatch drops back out again.
    if (ble.connectionState == BleConnectionState.connected && ble.isPaired) {
      _scheduledCallback = true;
      HapticFeedback.mediumImpact();
      context.read<DeviceState>().markPaired(name: ble.pairedDeviceName);
      Future.delayed(const Duration(milliseconds: 800), () {
        if (mounted) widget.onConnected?.call();
      });
    }
  }

  @override
  void dispose() {
    _ble?.removeListener(_onBleChanged);
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ble = context.watch<BleState>();

    // Permission denied
    if (ble.scanState == BleScanState.permissionDenied) {
      return _PermissionDeniedView(
        blocked: ble.setupIssue == BleSetupIssue.permissionBlocked,
        onRetry: () => ble.startScan(),
        onOpenSettings: ble.openSettings,
      );
    }

    // Connecting to a specific device, or verifying it's really a
    // CalmWatch before the panel treats it as paired.
    if (ble.connectionState == BleConnectionState.connecting || ble.isVerifying) {
      return _ConnectingView(deviceName: ble.connectingDeviceName ?? 'CalmWatch');
    }

    // Connected — brief success state
    if (ble.connectionState == BleConnectionState.connected && ble.isPaired) {
      return _ConnectedView(deviceName: ble.pairedDeviceName ?? 'CalmWatch');
    }

    // Auto-reconnect gave up after several tries.
    if (ble.connectionState == BleConnectionState.failed && ble.isPaired) {
      return _ConnectionFailedView(
        message: ble.failureMessage,
        onRetry: () => ble.reconnect(),
        onScanInstead: () {
          ble.disconnect();
          ble.startScan();
        },
      );
    }

    // Auto-reconnecting to a previously paired device
    if (ble.autoReconnecting && ble.isPaired) {
      return _AutoReconnectView(
        deviceName: ble.pairedDeviceName ?? 'CalmWatch',
        onScanInstead: () {
          ble.disconnect();
          ble.startScan();
        },
      );
    }

    // Scanning or idle (showing results)
    return _ScanView(
      ble: ble,
      pulseController: _pulseController,
      compact: widget.compact,
      onDeviceTap: (device) => ble.connectToDevice(device.id, device.name),
      onRetry: () => ble.startScan(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sub-views
// ─────────────────────────────────────────────────────────────────────────────

class _ScanView extends StatelessWidget {
  final BleState ble;
  final AnimationController pulseController;
  final bool compact;
  final void Function(dynamic device) onDeviceTap;
  final VoidCallback onRetry;

  const _ScanView({
    required this.ble,
    required this.pulseController,
    required this.onDeviceTap,
    required this.onRetry,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final isScanning = ble.scanState == BleScanState.scanning;
    final devices = ble.discoveredDevices;
    final radarSize = compact ? 88.0 : 120.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Scan animation
        Center(
          child: SizedBox(
            width: radarSize,
            height: radarSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (isScanning)
                  AnimatedBuilder(
                    animation: pulseController,
                    builder: (_, __) => Container(
                      width: radarSize * (0.6 + 0.4 * pulseController.value),
                      height: radarSize * (0.6 + 0.4 * pulseController.value),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.primary
                              .withValues(alpha: 1.0 - pulseController.value),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                Container(
                  width: radarSize * 0.53,
                  height: radarSize * 0.53,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isScanning ? Icons.bluetooth_searching : Icons.bluetooth,
                    color: AppColors.primary,
                    size: compact ? 24 : 30,
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: compact ? 12 : 16),
        Text(
          isScanning
              ? 'Searching for CalmWatch devices…'
              : devices.isEmpty
                  ? 'No devices found'
                  : '${devices.length} device${devices.length == 1 ? '' : 's'} found',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        SizedBox(height: compact ? 12 : 16),

        // Device list
        devices.isEmpty
            ? Padding(
                padding: EdgeInsets.symmetric(vertical: compact ? 16 : 32),
                child: Center(
                  child: isScanning
                      ? const SizedBox()
                      : const Text(
                          'Make sure your CalmWatch is powered on\nand nearby.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            height: 1.5,
                          ),
                        ),
                ),
              )
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: devices.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final device = devices[i];
                  return _DeviceTile(
                    name: device.name,
                    rssi: device.rssi,
                    onTap: () => onDeviceTap(device),
                  );
                },
              ),

        // Error display
        if (ble.connectionError != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFCE3E3),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: AppColors.danger, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ble.connectionError!,
                    style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],

        SizedBox(height: compact ? 10 : 12),
        ElevatedButton(
          onPressed: isScanning ? null : onRetry,
          child: Text(isScanning ? 'Scanning…' : 'Scan Again'),
        ),
        if (!compact) ...[
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _showHelp(context),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              side: const BorderSide(color: AppColors.divider),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text('Need help pairing?'),
          ),
        ],
      ],
    );
  }

  VoidCallback _showHelp(BuildContext context) {
    return () {
      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Need help pairing?', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              const Text(
                '1. Make sure Bluetooth is turned on in your phone\'s settings.\n'
                '2. Ensure the CalmWatch is powered on and nearby (within 5 meters).\n'
                '3. If the device doesn\'t appear, try restarting the watch.\n'
                '4. On some phones, Location Services must be enabled for '
                'Bluetooth scanning to work.',
                style: TextStyle(color: AppColors.textSecondary, height: 1.5),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      );
    };
  }
}

class _DeviceTile extends StatelessWidget {
  final String name;
  final int rssi;
  final VoidCallback onTap;

  const _DeviceTile({required this.name, required this.rssi, required this.onTap});

  IconData _signalIcon() {
    if (rssi > -60) return Icons.signal_cellular_4_bar;
    if (rssi > -75) return Icons.signal_cellular_alt;
    return Icons.signal_cellular_alt_1_bar;
  }

  String _signalLabel() {
    if (rssi > -60) return 'Strong';
    if (rssi > -75) return 'Good';
    return 'Weak';
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: AppTheme.cardDecoration(),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.watch, color: AppColors.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  const Text('Tap to connect', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Icon(_signalIcon(), size: 18, color: AppColors.textSecondary),
                Text(_signalLabel(), style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectingView extends StatelessWidget {
  final String deviceName;
  const _ConnectingView({required this.deviceName});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 64, height: 64, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(height: 24),
          Text('Connecting to $deviceName…', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          const SizedBox(height: 8),
          const Text('Please keep the watch nearby.', style: TextStyle(color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

class _ConnectedView extends StatelessWidget {
  final String deviceName;
  const _ConnectedView({required this.deviceName});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(color: Color(0xFFE6F9EF), shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, color: Color(0xFF22C55E), size: 40),
          ),
          const SizedBox(height: 24),
          Text('$deviceName Connected!', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          const SizedBox(height: 8),
          const Text('Setting up your dashboard…', style: TextStyle(color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

class _AutoReconnectView extends StatelessWidget {
  final String deviceName;
  final VoidCallback onScanInstead;

  const _AutoReconnectView({required this.deviceName, required this.onScanInstead});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 64, height: 64, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(height: 24),
          Text('Reconnecting to $deviceName…', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          const SizedBox(height: 8),
          const Text(
            'Trying to reach your previously paired watch.',
            style: TextStyle(color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: onScanInstead,
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppColors.divider),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text('Scan for a different device'),
          ),
        ],
      ),
    );
  }
}

class _PermissionDeniedView extends StatelessWidget {
  final bool blocked;
  final VoidCallback onRetry;
  final Future<bool> Function() onOpenSettings;
  const _PermissionDeniedView({
    required this.onRetry,
    required this.onOpenSettings,
    this.blocked = false,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: Color(0xFFFCEEE3), shape: BoxShape.circle),
              child: const Icon(Icons.bluetooth_disabled, color: Color(0xFFF97316), size: 36),
            ),
            const SizedBox(height: 24),
            const Text('Bluetooth Permission Required', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            const SizedBox(height: 8),
            Text(
              blocked
                  ? 'Bluetooth and Location access were blocked. Open Settings '
                      'to turn them on for CalmWatch.'
                  : 'CalmWatch needs Bluetooth and Location access to find '
                      'and connect to your watch.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: blocked ? () => onOpenSettings() : onRetry,
              child: Text(blocked ? 'Open Settings' : 'Try Again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectionFailedView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onScanInstead;

  const _ConnectionFailedView({
    required this.message,
    required this.onRetry,
    required this.onScanInstead,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: Color(0xFFFCEEE3), shape: BoxShape.circle),
              child: const Icon(Icons.error_outline, color: Color(0xFFF97316), size: 36),
            ),
            const SizedBox(height: 24),
            const Text('Couldn\'t connect', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 24),
            ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: onScanInstead,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.divider),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Scan for a different device'),
            ),
          ],
        ),
      ),
    );
  }
}
