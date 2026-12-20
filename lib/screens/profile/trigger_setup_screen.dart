import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/trigger_checklist.dart';

/// Lets a Guardian tell CalmWatch what tends to set the child off.
/// This is what the "suggested interventions" copy on the Dashboard
/// draws from, and — once the watch firmware side exists — is the
/// profile that would sync over BLE so the device's own stress-scoring
/// can be tuned per-child instead of using one generic threshold.
///
/// New accounts see this same checklist as part of sign-up onboarding
/// (screens/onboarding/trigger_onboarding_screen.dart) — this screen is
/// for editing it later from Profile.
class TriggerSetupScreen extends StatelessWidget {
  const TriggerSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileState>();

    return Scaffold(
      appBar: AppBar(title: const Text('Sensory Triggers')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.cardDecoration(color: const Color(0xFFF1F2FC)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, color: AppColors.primary, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Select what tends to trigger sensory overload for ${profile.child.name}. '
                    'This shapes the suggested interventions on the Dashboard and, once the '
                    'watch supports it, helps tune its stress detection for this child specifically.',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const TriggerChecklist(),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
