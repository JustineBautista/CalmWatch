import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../state/ble_state.dart';
import '../../theme/app_theme.dart';
import '../../services/ble_service.dart';
import '../dashboard/dashboard_screen.dart';
import '../history/history_screen.dart';
import '../notifications/notifications_screen.dart';
import '../profile/profile_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  static const _screens = [
    DashboardScreen(),
    HistoryScreen(),
    NotificationsScreen(),
    ProfileScreen(),
  ];

  void _selectTab(int index) {
    if (_index == index) return;
    HapticFeedback.selectionClick();
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<NotificationsState>().unreadCount;
    final bleConnected =
        context.watch<BleState>().connectionState == BleConnectionState.connected;
    final state = context.select<DeviceState, StressState>((d) => d.currentState);
    final childName = context.select<ProfileState, String>((p) => p.child.name);

    // Guardians shouldn't have to sit on the Dashboard to notice a child in
    // distress: on every other tab, an elevated/overwhelmed state surfaces
    // as a banner that jumps straight back to the live view.
    final showAlertBanner = bleConnected &&
        _index != 0 &&
        (state == StressState.elevated || state == StressState.overwhelmed);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: showAlertBanner
                  ? _AlertBanner(
                      state: state,
                      childName: childName,
                      onTap: () => _selectTab(0),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            Expanded(child: IndexedStack(index: _index, children: _screens)),
          ],
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _selectTab,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            NavigationDestination(
              icon: Badge(
                smallSize: 8,
                backgroundColor: AppColors.success,
                isLabelVisible: bleConnected,
                child: const Icon(Icons.favorite_border_rounded),
              ),
              selectedIcon: Badge(
                smallSize: 8,
                backgroundColor: AppColors.success,
                isLabelVisible: bleConnected,
                child: const Icon(Icons.favorite_rounded),
              ),
              label: 'Live',
            ),
            const NavigationDestination(
              icon: Icon(Icons.insights_outlined),
              selectedIcon: Icon(Icons.insights_rounded),
              label: 'History',
            ),
            NavigationDestination(
              icon: Badge(
                smallSize: 8,
                backgroundColor: AppColors.danger,
                isLabelVisible: unread > 0,
                child: const Icon(Icons.notifications_none_rounded),
              ),
              selectedIcon: Badge(
                smallSize: 8,
                backgroundColor: AppColors.danger,
                isLabelVisible: unread > 0,
                child: const Icon(Icons.notifications_rounded),
              ),
              label: 'Alerts',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}

class _AlertBanner extends StatelessWidget {
  final StressState state;
  final String childName;
  final VoidCallback onTap;

  const _AlertBanner({
    required this.state,
    required this.childName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final first = childName.trim().split(RegExp(r'\s+')).first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Semantics(
        button: true,
        label: '$first is ${state.label.toLowerCase()}. Tap to open the live view.',
        child: Material(
          color: state.color,
          borderRadius: AppRadius.radiusMd,
          child: InkWell(
            borderRadius: AppRadius.radiusMd,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(state.icon, color: Colors.white, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '$first is ${state.label.toLowerCase()} — tap to view',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
