import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../services/ble_protocol.dart';
import '../../services/ble_service.dart';
import '../../state/ble_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/battery_icon.dart';

/// Remote control panel for switching the watch's LCD display.
///
/// Accessible from the Dashboard header. Shows the currently active screen
/// on the watch and lets the caregiver tap to switch between display modes.
class ControlPanelScreen extends StatelessWidget {
  const ControlPanelScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ble = context.watch<BleState>();
    final connected =
        ble.connectionState == BleConnectionState.connected;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Control Panel'),
        actions: [
          if (connected)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    ble.isCharging
                        ? Icons.battery_charging_full
                        : batteryIconFor(ble.batteryLevel),
                    size: 18,
                    color: ble.batteryLevel > 20
                        ? AppColors.success
                        : AppColors.danger,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${ble.batteryLevel}%',
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Connection banner ──
              if (!connected) ...[
                _DisconnectedBanner(ble: ble),
                const SizedBox(height: 16),
              ],

              // ── Auto-alert indicator ──
              if (ble.autoAlertActive && ble.manualOverride != null) ...[
                _AutoAlertBanner(ble: ble),
                const SizedBox(height: 16),
              ],

              // ── Active screen ──
              const _SectionLabel('ACTIVE SCREEN'),
              const SizedBox(height: 8),
              _ActiveScreenCard(ble: ble),
              const SizedBox(height: 20),

              // ── Alert states ──
              const _SectionLabel('ALERT STATES'),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _ScreenButton(
                      screen: WatchScreen.alertGreen,
                      color: const Color(0xFF22C55E),
                      ble: ble,
                      enabled: connected,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ScreenButton(
                      screen: WatchScreen.alertYellow,
                      color: AppColors.info,
                      ble: ble,
                      enabled: connected,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _ScreenButton(
                      screen: WatchScreen.alertOrange,
                      color: AppColors.warning,
                      ble: ble,
                      enabled: connected,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ScreenButton(
                      screen: WatchScreen.alertRed,
                      color: const Color(0xFFEF4444),
                      ble: ble,
                      enabled: connected,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ── Other views ──
              const _SectionLabel('OTHER VIEWS'),
              const SizedBox(height: 8),
              _ScreenButton(
                screen: WatchScreen.statusHome,
                color: AppColors.primary,
                ble: ble,
                enabled: connected,
              ),
              const SizedBox(height: 10),
              _ScreenButton(
                screen: WatchScreen.calmingAnimation,
                color: const Color(0xFF8B5CF6),
                ble: ble,
                enabled: connected,
              ),
              const SizedBox(height: 10),
              _ScreenButton(
                screen: WatchScreen.batteryStatus,
                color: const Color(0xFF64748B),
                ble: ble,
                enabled: connected,
              ),

              const SizedBox(height: 20),

              // ── Footer ──
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.infoSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline, size: 16, color: AppColors.info),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Automatic alerts from the watch will override '
                        'manual selections and restore them when cleared.',
                        style: TextStyle(
                          color: AppColors.infoText,
                          fontSize: 12,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Private widgets
// ─────────────────────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textSecondary,
        fontWeight: FontWeight.w600,
        fontSize: 12,
        letterSpacing: 0.6,
      ),
    );
  }
}

class _ActiveScreenCard extends StatelessWidget {
  final BleState ble;
  const _ActiveScreenCard({required this.ble});

  @override
  Widget build(BuildContext context) {
    final screen = ble.activeScreen;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration().copyWith(
        border: Border.all(color: AppColors.primary, width: 2),
      ),
      child: Row(
        children: [
          Text(screen.icon, style: const TextStyle(fontSize: 28)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  screen.label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  ble.autoAlertActive
                      ? 'Auto-alert active'
                      : 'Currently showing on watch',
                  style: TextStyle(
                    color: ble.autoAlertActive
                        ? AppColors.danger
                        : AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: ble.autoAlertActive
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
          if (ble.pendingScreen != null)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            const Icon(Icons.check_circle, color: AppColors.primary, size: 22),
        ],
      ),
    );
  }
}

class _ScreenButton extends StatelessWidget {
  final WatchScreen screen;
  final Color color;
  final BleState ble;
  final bool enabled;

  const _ScreenButton({
    required this.screen,
    required this.color,
    required this.ble,
    required this.enabled,
  });

  bool get _isActive => ble.activeScreen == screen;
  bool get _isPending => ble.pendingScreen == screen;
  bool get _isDisabled => !enabled || (ble.pendingScreen != null && !_isPending);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _isDisabled || _isActive
          ? null
          : () => _onTap(context),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: _isActive
              ? color.withValues(alpha: 0.10)
              : _isDisabled
                  ? const Color(0xFFF4F5FA)
                  : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _isActive
                ? color
                : _isDisabled
                    ? AppColors.divider
                    : const Color(0xFFE7E8F0),
            width: _isActive ? 2 : 1,
          ),
          boxShadow: _isActive
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.15),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Text(screen.icon, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                screen.label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: _isDisabled
                      ? AppColors.textSecondary
                      : AppColors.textPrimary,
                ),
              ),
            ),
            if (_isPending)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (_isActive)
              Icon(Icons.check_circle, color: color, size: 20),
          ],
        ),
      ),
    );
  }

  Future<void> _onTap(BuildContext context) async {
    HapticFeedback.selectionClick();
    final success = await ble.sendScreenCommand(screen);
    if (!context.mounted) return;
    if (success) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.vibrate();
      AppSnackbar.error(context, ble.lastCommandError ?? 'Command failed.');
    }
  }
}

class _DisconnectedBanner extends StatelessWidget {
  final BleState ble;
  const _DisconnectedBanner({required this.ble});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.bluetooth_disabled, color: AppColors.danger, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              ble.autoReconnecting
                  ? 'Reconnecting to ${ble.pairedDeviceName ?? "watch"}…'
                  : 'Watch disconnected. Connect a device to use the control panel.',
              style: const TextStyle(
                color: AppColors.dangerText,
                fontSize: 13,
                height: 1.3,
              ),
            ),
          ),
          if (ble.autoReconnecting)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.danger,
              ),
            ),
        ],
      ),
    );
  }
}

class _AutoAlertBanner extends StatelessWidget {
  final BleState ble;
  const _AutoAlertBanner({required this.ble});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: AppColors.warning, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Auto-alert active — showing ${ble.activeScreen.label}. '
              'Will return to ${ble.manualOverride?.label ?? "Home"} '
              'when cleared.',
              style: const TextStyle(
                color: AppColors.warningText,
                fontSize: 13,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
