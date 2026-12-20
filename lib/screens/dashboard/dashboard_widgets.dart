import 'dart:async';
import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../services/ble_protocol.dart';
import '../../services/ble_service.dart';
import '../../state/app_state.dart';
import '../../state/ble_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/battery_icon.dart';
import '../control_panel/control_panel_screen.dart';
import '../history/history_screen.dart';
import '../pairing/ble_pairing_panel.dart';

// ─────────────────────────────────────────────────────────────────────────
// Small shared helpers
// ─────────────────────────────────────────────────────────────────────────

String _firstName(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  return parts.isEmpty ? 'Your child' : parts.first;
}

String relativeTime(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 10) return 'just now';
  if (d.inSeconds < 60) return '${d.inSeconds}s ago';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

bool _reduceMotion(BuildContext context) => MediaQuery.of(context).disableAnimations;

/// Fades + lifts a card in when the dashboard first appears. Later cards
/// take slightly longer, which reads as a gentle stagger. Skipped entirely
/// when the phone's "reduce motion" setting is on.
class FadeSlideIn extends StatelessWidget {
  final int index;
  final Widget child;
  const FadeSlideIn({super.key, required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    if (_reduceMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 320 + index * 90),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 14), child: child),
      ),
      child: child,
    );
  }
}

/// Slow "breathing" pulse — deliberately calm (4 s cycle, ~3% scale) since
/// the audience is sensory-sensitive. Static under "reduce motion".
class _Pulse extends StatefulWidget {
  final Widget child;
  final Duration duration;
  final double minScale;
  final double maxScale;
  final double minOpacity;
  const _Pulse({
    required this.child,
    this.duration = const Duration(seconds: 4),
    this.minScale = 1.0,
    this.maxScale = 1.035,
    this.minOpacity = 1.0,
  });

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.duration);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduceMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = _c.drive(CurveTween(curve: Curves.easeInOut));
    return AnimatedBuilder(
      animation: curved,
      builder: (context, child) {
        final t = curved.value;
        return Opacity(
          opacity: widget.minOpacity + (1 - widget.minOpacity) * t,
          child: Transform.scale(
            scale: widget.minScale + (widget.maxScale - widget.minScale) * t,
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Hero: current state
// ─────────────────────────────────────────────────────────────────────────

class StateHeroCard extends StatelessWidget {
  const StateHeroCard({super.key});

  String _subtitle(StressState state, String first) {
    switch (state) {
      case StressState.calm:
        return '$first is regulated and settled.';
      case StressState.mild:
        return 'Early signs of tension — keep an eye out.';
      case StressState.elevated:
        return 'Stress is rising. A quiet space may help.';
      case StressState.overwhelmed:
        return 'Start the calming routine now.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final device = context.watch<DeviceState>();
    final first = _firstName(context.select<ProfileState, String>((p) => p.child.name));
    final state = device.currentState;
    final score = device.stressScore;
    final gradient = state.heroGradient;
    final alertMinutes = device.durationMinutes;

    return Semantics(
      label: '$first: ${state.headline}. Stress score $score out of 100.',
      child: GestureDetector(
        // Demo helper — only while no real readings are flowing.
        onLongPress: device.isLive ? null : device.cycleDemoState,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: gradient.last.withValues(alpha: 0.32),
                blurRadius: 26,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    'RIGHT NOW',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const Spacer(),
                  const _LiveBadge(),
                ],
              ),
              const SizedBox(height: 14),
              _Pulse(
                child: SizedBox(
                  width: 168,
                  height: 168,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: (score / 100).clamp(0.0, 1.0)),
                    duration: const Duration(milliseconds: 800),
                    curve: Curves.easeOutCubic,
                    builder: (context, progress, _) => CustomPaint(
                      painter: _GaugePainter(progress: progress),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(state.icon, color: Colors.white, size: 30),
                            const SizedBox(height: 2),
                            Text(
                              '$score',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 44,
                                fontWeight: FontWeight.w800,
                                height: 1.05,
                              ),
                            ),
                            Text(
                              'stress score',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Text(
                  state.headline,
                  key: ValueKey(state),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _subtitle(state, first),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 14,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      alertMinutes > 0 ? Icons.timer_outlined : Icons.check_circle_outline,
                      color: Colors.white,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      alertMinutes > 0 ? 'Alert active for $alertMinutes min' : 'No active alert',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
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

class _GaugePainter extends CustomPainter {
  final double progress;
  const _GaugePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    const startAngle = 3 * math.pi / 4; // 135°, gauge opens at the bottom
    const totalSweep = 3 * math.pi / 2; // 270°
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.25);
    canvas.drawArc(rect, startAngle, totalSweep, false, track);

    if (progress > 0.005) {
      final arc = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = Colors.white;
      canvas.drawArc(rect, startAngle, totalSweep * progress, false, arc);
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.progress != progress;
}

class _LiveBadge extends StatefulWidget {
  const _LiveBadge();

  @override
  State<_LiveBadge> createState() => _LiveBadgeState();
}

class _LiveBadgeState extends State<_LiveBadge> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Re-evaluate "LIVE" / "x min ago" without needing new data to arrive.
    _tick = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final device = context.watch<DeviceState>();
    final live = device.isLive;
    final label = live ? 'LIVE' : 'Updated ${relativeTime(device.lastUpdated)}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (live)
            _Pulse(
              duration: const Duration(milliseconds: 1400),
              minScale: 0.8,
              maxScale: 1.15,
              minOpacity: 0.55,
              child: Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              ),
            )
          else
            const Icon(Icons.schedule_rounded, color: Colors.white, size: 13),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 11.5,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Watch connection + health
// ─────────────────────────────────────────────────────────────────────────

class WatchStatusCard extends StatelessWidget {
  const WatchStatusCard({super.key});

  @override
  Widget build(BuildContext context) {
    final device = context.watch<DeviceState>();
    final ble = context.watch<BleState>();
    final connected = ble.connectionState == BleConnectionState.connected;
    final name = ble.pairedDeviceName ?? device.deviceName;
    final battery = connected ? ble.batteryLevel : device.batteryPercent;
    final lowBattery = battery <= 20 && !ble.isCharging;
    final statusLabel = connected
        ? 'Connected'
        : ble.autoReconnecting || ble.connectionState == BleConnectionState.connecting
            ? 'Reconnecting…'
            : 'Disconnected';

    // Actionable hints — say what to do, not just that something is wrong.
    String? hint;
    if (connected && !ble.sensorsOk) {
      hint = 'A sensor isn\'t responding. Check the watch fit; it retries automatically.';
    } else if (connected && device.isLive && !device.ppgContact) {
      hint = 'The watch can\'t feel the wrist — snug the strap for heart-rate readings.';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: connected ? AppColors.primarySoft : AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  connected ? Icons.watch_rounded : Icons.bluetooth_disabled_rounded,
                  size: 22,
                  color: connected ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: connected ? AppColors.success : AppColors.textSecondary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          statusLabel,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: lowBattery ? AppColors.dangerSoft : AppColors.successSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      ble.isCharging ? Icons.battery_charging_full : batteryIconFor(battery),
                      size: 16,
                      color: lowBattery ? AppColors.dangerText : AppColors.successText,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$battery%',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: lowBattery ? AppColors.dangerText : AppColors.successText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (hint != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.warningText),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      hint,
                      style: const TextStyle(
                        color: AppColors.warningText,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Quick actions
// ─────────────────────────────────────────────────────────────────────────

class QuickActionsRow extends StatelessWidget {
  const QuickActionsRow({super.key});

  Future<void> _send(BuildContext context, WatchScreen screen) async {
    final ble = context.read<BleState>();
    final ok = await ble.sendScreenCommand(screen);
    if (!context.mounted) return;
    if (ok) {
      AppSnackbar.success(context, 'Watch is showing ${screen.label.toLowerCase()}.');
    } else {
      AppSnackbar.error(context, ble.lastCommandError ?? 'Command failed.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ble = context.watch<BleState>();
    final locked = ble.autoAlertActive;
    final enabled = ble.connectionState == BleConnectionState.connected && !locked;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _ActionButton(
                icon: Icons.self_improvement_rounded,
                label: 'Calming mode',
                busy: ble.pendingScreen == WatchScreen.calmingAnimation,
                enabled: enabled,
                highlighted: true,
                onTap: () => _send(context, WatchScreen.calmingAnimation),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ActionButton(
                icon: Icons.watch_rounded,
                label: 'Watch home',
                busy: ble.pendingScreen == WatchScreen.statusHome,
                enabled: enabled,
                onTap: () => _send(context, WatchScreen.statusHome),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ActionButton(
                icon: Icons.tune_rounded,
                label: 'All screens',
                enabled: true,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ControlPanelScreen()),
                ),
              ),
            ),
          ],
        ),
        if (locked) ...[
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 14, color: AppColors.textSecondary),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'The watch is handling an alert, so manual screens are locked.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool enabled;
  final bool busy;
  final bool highlighted;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
    this.busy = false,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final bg = highlighted ? AppColors.primary : Colors.white;
    final fg = highlighted ? Colors.white : AppColors.textPrimary;

    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: label,
        child: Material(
          color: bg,
          borderRadius: AppRadius.radiusLg,
          child: InkWell(
            borderRadius: AppRadius.radiusLg,
            onTap: enabled && !busy ? onTap : null,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              decoration: BoxDecoration(
                borderRadius: AppRadius.radiusLg,
                border: highlighted ? null : Border.all(color: AppColors.divider),
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: 24,
                    child: busy
                        ? Padding(
                            padding: const EdgeInsets.all(2),
                            child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
                          )
                        : Icon(icon, color: highlighted ? Colors.white : AppColors.primary, size: 24),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Vitals
// ─────────────────────────────────────────────────────────────────────────

class VitalsGrid extends StatelessWidget {
  const VitalsGrid({super.key});

  @override
  Widget build(BuildContext context) {
    final device = context.watch<DeviceState>();
    final vitals = device.vitals;
    // Only judge "no reading" on real data; sample/demo values are shown as-is.
    final live = device.isLive;
    final noHr = live && (vitals.heartRate == 0 || !device.ppgContact);
    final noHrv = live && (vitals.hrv == 0 || !device.ppgContact);
    final noGsr = live && !device.gsrValid;

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.35,
      children: [
        _VitalTile(
          icon: Icons.favorite_rounded,
          iconBg: AppColors.heartBg,
          iconColor: AppColors.heartIcon,
          value: noHr ? '--' : '${vitals.heartRate}',
          unit: noHr ? '' : 'bpm',
          label: 'Heart rate',
          hint: noHr ? 'No reading — check strap' : null,
        ),
        _VitalTile(
          icon: Icons.show_chart_rounded,
          iconBg: AppColors.hrvBg,
          iconColor: AppColors.hrvIcon,
          value: noHrv ? '--' : '${vitals.hrv}',
          unit: noHrv ? '' : 'ms',
          label: 'HRV',
          hint: noHrv ? 'Needs a steady pulse' : null,
        ),
        _VitalTile(
          icon: Icons.water_drop_rounded,
          iconBg: AppColors.gsrBg,
          iconColor: AppColors.gsrIcon,
          value: noGsr ? '--' : vitals.gsr.toStringAsFixed(1),
          unit: noGsr ? '' : 'µS',
          label: 'Skin response',
          hint: noGsr ? 'Sensor not reading' : null,
        ),
        _VitalTile(
          icon: Icons.directions_run_rounded,
          iconBg: AppColors.motionBg,
          iconColor: AppColors.motionIcon,
          value: vitals.motion.label,
          unit: '',
          label: 'Movement',
        ),
      ],
    );
  }
}

class _VitalTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String value;
  final String unit;
  final String label;
  final String? hint;

  const _VitalTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.value,
    required this.unit,
    required this.label,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label ${unit.isEmpty ? value : '$value $unit'}${hint == null ? '' : ', $hint'}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: AppTheme.cardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 16, color: iconColor),
            ),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 24)),
                  if (unit.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    Text(
                      unit,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            if (hint != null)
              Text(
                hint!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.warningText, fontSize: 11),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Trend
// ─────────────────────────────────────────────────────────────────────────

class TrendChartCard extends StatelessWidget {
  const TrendChartCard({super.key});

  @override
  Widget build(BuildContext context) {
    final device = context.watch<DeviceState>();
    final state = device.currentState;
    final trend = device.trend;
    final hasData = trend.length >= 2;
    final peak = trend.isEmpty ? 0 : (trend.reduce(math.max) * 100).round();
    final avg = trend.isEmpty
        ? 0
        : ((trend.reduce((a, b) => a + b) / trend.length) * 100).round();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Stress trend', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: state.lightBg, borderRadius: BorderRadius.circular(20)),
                child: Text(
                  state.label,
                  style: TextStyle(color: state.color, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ],
          ),
          if (hasData) ...[
            const SizedBox(height: 4),
            Text(
              'Peak $peak · Average $avg',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 120,
            child: !hasData
                ? const Center(
                    child: Text(
                      'Collecting readings…',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                    ),
                  )
                : LineChart(
                    LineChartData(
                      gridData: const FlGridData(show: false),
                      titlesData: const FlTitlesData(show: false),
                      borderData: FlBorderData(show: false),
                      minY: 0,
                      maxY: 1,
                      lineTouchData: const LineTouchData(enabled: false),
                      extraLinesData: ExtraLinesData(
                        horizontalLines: [
                          HorizontalLine(
                            y: 0.5,
                            color: AppColors.divider,
                            strokeWidth: 1,
                            dashArray: [5, 5],
                          ),
                        ],
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: [
                            for (int i = 0; i < trend.length; i++)
                              FlSpot(i.toDouble(), trend[i].clamp(0.0, 1.0)),
                          ],
                          isCurved: true,
                          curveSmoothness: 0.25,
                          color: state.color,
                          barWidth: 3,
                          dotData: const FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show: true,
                            color: state.color.withValues(alpha: 0.14),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Earlier', style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
              Text('Now', style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Suggested intervention
// ─────────────────────────────────────────────────────────────────────────

class SuggestedInterventionCard extends StatelessWidget {
  const SuggestedInterventionCard({super.key});

  @override
  Widget build(BuildContext context) {
    final device = context.watch<DeviceState>();
    final profile = context.watch<ProfileState>().child;
    final triggers = profile.knownTriggers;
    final state = device.currentState;
    final showTriggers = triggers.isNotEmpty &&
        (state == StressState.elevated || state == StressState.overwhelmed);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: AppRadius.radiusXl,
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.auto_awesome_rounded, color: AppColors.primary, size: 18),
              ),
              const SizedBox(width: 10),
              const Text('Suggested for now', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            state.interventionText(_firstName(profile.name)),
            style: const TextStyle(color: AppColors.textSecondary, height: 1.45, fontSize: 13.5),
          ),
          if (showTriggers) ...[
            const SizedBox(height: 12),
            const Text(
              'Known triggers to check for',
              style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in triggers)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Offline / not paired
// ─────────────────────────────────────────────────────────────────────────

class DeviceOfflineView extends StatelessWidget {
  const DeviceOfflineView({super.key});

  @override
  Widget build(BuildContext context) {
    final device = context.watch<DeviceState>();
    final ble = context.watch<BleState>();
    final first = _firstName(context.select<ProfileState, String>((p) => p.child.name));
    final reconnecting = device.reconnecting || ble.autoReconnecting;
    final neverPaired = !ble.isPaired;

    // No watch on record yet: pair right here on the Dashboard — scan and
    // connect inline. This view disappears on its own once the watch connects.
    if (neverPaired) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Column(
                children: [
                  const _StatusOrb(icon: Icons.watch_rounded, color: AppColors.primary),
                  const SizedBox(height: 18),
                  const Text('Pair your CalmWatch', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
                  const SizedBox(height: 8),
                  Text(
                    'Connect over Bluetooth to start monitoring $first.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const BlePairingPanel(compact: true),
          ],
        ),
      );
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StatusOrb(
              icon: reconnecting ? Icons.bluetooth_searching_rounded : Icons.bluetooth_disabled_rounded,
              color: AppColors.textSecondary,
              pulse: reconnecting,
            ),
            const SizedBox(height: 20),
            Text(
              reconnecting ? 'Looking for the watch…' : 'Watch is offline',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
            ),
            const SizedBox(height: 8),
            Text(
              reconnecting
                  ? 'Trying to reach ${ble.pairedDeviceName ?? device.deviceName}. This can take a few seconds.'
                  : 'CalmWatch isn\'t sending data. $first\'s watch may be out of range, charging, or switched off.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: AppTheme.cardDecoration(),
              child: Column(
                children: [
                  const Text('Last seen', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  const SizedBox(height: 4),
                  Text(
                    '${TimeOfDay.fromDateTime(device.lastSeen).format(context)} · ${relativeTime(device.lastSeen)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: reconnecting ? null : ble.reconnect,
              icon: reconnecting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.refresh_rounded),
              label: Text(reconnecting ? 'Connecting…' : 'Retry connection'),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(),
                    body: const SafeArea(child: HistoryScreen()),
                  ),
                ),
              ),
              child: const Text('View history'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusOrb extends StatelessWidget {
  final IconData icon;
  final Color color;
  final bool pulse;
  const _StatusOrb({required this.icon, required this.color, this.pulse = false});

  @override
  Widget build(BuildContext context) {
    final orb = Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), shape: BoxShape.circle),
      child: Center(
        child: Container(
          width: 62,
          height: 62,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
          child: Icon(icon, color: color, size: 30),
        ),
      ),
    );
    return pulse ? _Pulse(duration: const Duration(seconds: 2), maxScale: 1.08, child: orb) : orb;
  }
}
