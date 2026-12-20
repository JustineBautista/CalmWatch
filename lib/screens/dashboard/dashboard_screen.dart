import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../../state/ble_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/name_utils.dart';
import '../control_panel/control_panel_screen.dart';
import '../watch_style/watch_style_screen.dart';
import 'dashboard_widgets.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = context.select<DeviceState, bool>((device) => device.connected);
    final childName = context.select<ProfileState, String>((profile) => profile.child.name);
    final overrideActive = context.select<BleState, bool>(
      (ble) => ble.manualOverride != null && !ble.autoAlertActive,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [AppColors.primary, AppColors.primaryDark],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Center(
                  child: Text(
                    initialsFromName(childName),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _greeting(),
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                    ),
                    Text(
                      childName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Customize watch',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const WatchStyleScreen()),
                  );
                },
                style: IconButton.styleFrom(backgroundColor: Colors.white),
                icon: const Icon(Icons.palette_outlined),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: overrideActive
                    ? 'Control Panel — manual screen active'
                    : 'Control Panel',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ControlPanelScreen()),
                  );
                },
                style: IconButton.styleFrom(backgroundColor: Colors.white),
                icon: Badge(
                  isLabelVisible: overrideActive,
                  smallSize: 9,
                  backgroundColor: AppColors.primary,
                  child: const Icon(Icons.tune_rounded),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: isConnected
                  ? const _LiveDashboard(key: ValueKey('live'))
                  : const DeviceOfflineView(key: ValueKey('offline')),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveDashboard extends StatelessWidget {
  const _LiveDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: const [
        FadeSlideIn(index: 0, child: StateHeroCard()),
        gap,
        FadeSlideIn(index: 1, child: WatchStatusCard()),
        gap,
        FadeSlideIn(index: 2, child: QuickActionsRow()),
        gap,
        FadeSlideIn(index: 3, child: VitalsGrid()),
        gap,
        FadeSlideIn(index: 4, child: TrendChartCard()),
        gap,
        FadeSlideIn(index: 5, child: SuggestedInterventionCard()),
      ],
    );
  }
}
