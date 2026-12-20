import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../theme/app_theme.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  static const _faqs = [
    (
      'Why does the dashboard show "Device Offline"?',
      'The watch lost its BLE/Wi-Fi connection — it may be out of range, powered off, '
          'or charging. Tap Retry Connection once it\'s back in range.',
    ),
    (
      'What do the four states mean?',
      'Calm, Mild, Elevated, and Overwhelmed reflect the stress score CalmWatch '
          'computes from heart rate, HRV, GSR, and motion. Higher scores mean stronger '
          'signs of sensory overload.',
    ),
    (
      'Can more than one guardian monitor the same child?',
      'Yes — anyone added to the Care Team on the Profile tab can sign in and see '
          'the same live dashboard.',
    ),
    (
      'How do I re-pair a replacement watch?',
      'Sign out isn\'t required — just go to Profile, tap your paired watch, '
          'choose Forget Device, then scan for the new watch over Bluetooth.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            decoration: AppTheme.cardDecoration(),
            child: Column(
              children: [
                for (final faq in _faqs)
                  ExpansionTile(
                    title: Text(faq.$1, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(faq.$2, style: const TextStyle(color: AppColors.textSecondary, height: 1.4)),
                    ],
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
                  leading: const Icon(Icons.mail_outline, color: AppColors.primary),
                  title: const Text('Email support'),
                  subtitle: const Text('support@calmwatch.app'),
                  onTap: () async {
                    final uri = Uri(
                      scheme: 'mailto',
                      path: 'support@calmwatch.app',
                      query: 'subject=CalmWatch%20Support',
                    );
                    final launched = await launchUrl(uri);
                    if (!launched && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('No mail app is set up on this device.')),
                      );
                    }
                  },
                ),
                const Divider(height: 1, color: AppColors.divider),
                const ListTile(
                  leading: Icon(Icons.info_outline, color: AppColors.textSecondary),
                  title: Text('App version'),
                  subtitle: Text('CalmWatch Companion 1.0.0'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
