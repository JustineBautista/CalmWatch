import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../shell/main_shell.dart';
import 'ble_pairing_panel.dart';

/// Full-screen BLE pairing flow shown right after login for a
/// never-paired account. Replaces the old QR-code / Enter-ID flow.
///
/// The actual scan/connect UI lives in [BlePairingPanel] so it can
/// also be embedded inline in the Dashboard — pairing or re-pairing a
/// watch never requires this dedicated screen once an account has
/// logged in at least once.
class PairDeviceScreen extends StatefulWidget {
  const PairDeviceScreen({super.key});

  @override
  State<PairDeviceScreen> createState() => _PairDeviceScreenState();
}

class _PairDeviceScreenState extends State<PairDeviceScreen> {
  bool _navigating = false;

  void _goToDashboard() {
    if (_navigating || !mounted) return;
    _navigating = true;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainShell()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              const Text(
                'SETUP',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 4),
              Text('Pair CalmWatch', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 20),
              Expanded(child: BlePairingPanel(onConnected: _goToDashboard)),
              const _SetupStepper(currentStep: 1),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Setup stepper (reused from original)
// ─────────────────────────────────────────────────────────────────────────────

class _SetupStepper extends StatelessWidget {
  final int currentStep;
  const _SetupStepper({required this.currentStep});

  @override
  Widget build(BuildContext context) {
    Widget pill(String label, int step) {
      final active = step == currentStep;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.textPrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: active ? null : Border.all(color: AppColors.divider),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : AppColors.textSecondary,
          ),
        ),
      );
    }

    Widget arrow() => const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: Text('→', style: TextStyle(color: AppColors.textSecondary)),
        );

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        pill('Login', 0),
        arrow(),
        pill('Pair Device', 1),
        arrow(),
        pill('Dashboard', 2),
      ],
    );
  }
}
