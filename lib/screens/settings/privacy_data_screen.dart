import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../auth/login_screen.dart';

class PrivacyDataScreen extends StatelessWidget {
  const PrivacyDataScreen({super.key});

  void _confirmDelete(BuildContext context) {
    bool deleting = false;
    String? error;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Delete account?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently removes your Guardian account and stops all monitoring '
                'access. This can\'t be undone.',
                style: TextStyle(color: AppColors.textSecondary, height: 1.4),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            TextButton(
              onPressed: deleting
                  ? null
                  : () async {
                      setDialogState(() => deleting = true);
                      final outcome = await context.read<AccountsState>().deleteAccount();
                      if (!dialogContext.mounted) return;
                      if (!outcome.success) {
                        setDialogState(() {
                          deleting = false;
                          error = outcome.error ?? 'Could not delete your account.';
                        });
                        return;
                      }
                      Navigator.pop(dialogContext);
                      if (!context.mounted) return;
                      context.read<AuthState>().logout();
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                        (route) => false,
                      );
                    },
              child: const Text('Delete', style: TextStyle(color: AppColors.danger)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsState>();

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & Data')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            decoration: AppTheme.cardDecoration(),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Share vitals with care team'),
                  subtitle: const Text('Teacher, therapist and other guardians can see live readings'),
                  value: settings.shareWithCareTeam,
                  onChanged: (v) => settings.setPrivacy(careTeam: v),
                ),
                const Divider(height: 1, color: AppColors.divider),
                SwitchListTile(
                  title: const Text('Share reports with therapist'),
                  subtitle: const Text('Weekly summaries are sent to the listed therapist'),
                  value: settings.shareWithTherapist,
                  onChanged: (v) => settings.setPrivacy(therapist: v),
                ),
                const Divider(height: 1, color: AppColors.divider),
                SwitchListTile(
                  title: const Text('Location sharing'),
                  subtitle: const Text('Include the watch\'s last known location in alerts'),
                  value: settings.locationSharing,
                  onChanged: (v) => settings.setPrivacy(location: v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: AppTheme.cardDecoration(),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.download_outlined, color: AppColors.primary),
                  title: const Text('Export my data'),
                  trailing: const Icon(Icons.chevron_right, color: AppColors.textSecondary),
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Preparing export — you\'ll get an email when it\'s ready.')),
                  ),
                ),
                const Divider(height: 1, color: AppColors.divider),
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: AppColors.danger),
                  title: const Text('Delete account', style: TextStyle(color: AppColors.danger)),
                  onTap: () => _confirmDelete(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
