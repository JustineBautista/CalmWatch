import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';

class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

  Future<void> _pickTime(BuildContext context, SettingsState settings, {required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? settings.quietHoursStart : settings.quietHoursEnd,
    );
    if (picked == null) return;
    settings.setQuietHours(
      isStart ? picked : settings.quietHoursStart,
      isStart ? settings.quietHoursEnd : picked,
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsState>();

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            decoration: AppTheme.cardDecoration(),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Overwhelmed alerts'),
                  subtitle: const Text('Highest priority — always recommended'),
                  value: settings.notifyOverwhelmed,
                  onChanged: (v) => settings.setNotification(overwhelmed: v),
                ),
                const Divider(height: 1, color: AppColors.divider),
                SwitchListTile(
                  title: const Text('Elevated stress alerts'),
                  value: settings.notifyElevated,
                  onChanged: (v) => settings.setNotification(elevated: v),
                ),
                const Divider(height: 1, color: AppColors.divider),
                SwitchListTile(
                  title: const Text('Caregiver notes'),
                  value: settings.notifyCaregiverNotes,
                  onChanged: (v) => settings.setNotification(caregiverNotes: v),
                ),
                const Divider(height: 1, color: AppColors.divider),
                SwitchListTile(
                  title: const Text('Weekly summary'),
                  value: settings.notifyWeeklySummary,
                  onChanged: (v) => settings.setNotification(weeklySummary: v),
                ),
                const Divider(height: 1, color: AppColors.divider),
                SwitchListTile(
                  title: const Text('Battery low warnings'),
                  value: settings.notifyBatteryLow,
                  onChanged: (v) => settings.setNotification(batteryLow: v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Quiet hours', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                const Text(
                  'Non-urgent notifications are muted during this window. Overwhelmed alerts always come through.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12, height: 1.4),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickTime(context, settings, isStart: true),
                        style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.divider)),
                        child: Text('From ${settings.quietHoursStart.format(context)}'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickTime(context, settings, isStart: false),
                        style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.divider)),
                        child: Text('To ${settings.quietHoursEnd.format(context)}'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
