import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

/// Generic starter privacy policy, written with the sensitivity level
/// this data needs (a minor's health-adjacent sensor data). Have an
/// actual lawyer/compliance review before real users' data flows
/// through this — especially for COPPA/HIPAA-adjacent obligations.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const _sections = [
    (
      'What we collect',
      'Guardian account details (name, email, phone); the monitored child\'s '
          'profile (name, age, diagnosis notes, school/therapist info you enter); '
          'and sensor readings from the paired watch (heart rate, HRV, GSR, '
          'motion, and the derived stress state).',
    ),
    (
      'How it\'s used',
      'To show the live dashboard, generate alerts and suggested interventions, '
          'build history and weekly summaries, and let Care Team members you\'ve '
          'added see the same information. We don\'t use this data for '
          'advertising.',
    ),
    (
      'Who can see it',
      'Only the Guardians and Care Team members explicitly added to the child\'s '
          'profile. You control the Privacy & Data settings for whether readings '
          'are shared with the wider care team or the listed therapist, and '
          'whether location is included.',
    ),
    (
      'Children\'s data',
      'The monitored child\'s data is entered and managed by their Guardian, not '
          'by the child themselves. We treat this as sensitive data given the '
          'child\'s age and any health-related notes attached to their profile.',
    ),
    (
      'Data retention & deletion',
      'Data is retained for as long as the account is active. You can export '
          'your data or request account deletion from Profile > Privacy & Data '
          'at any time.',
    ),
    (
      'Security',
      'We use reasonable technical and organizational measures to protect '
          'account and sensor data. No system is perfectly secure — if you '
          'suspect unauthorized access, change your password and contact '
          'support immediately.',
    ),
    (
      'Changes to this policy',
      'We\'ll update this page if how we handle data changes materially, and '
          'flag it in the app when we do.',
    ),
    (
      'Contact',
      'Privacy questions or data requests can be sent to [privacy@calmwatch.app].',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Last updated: [date]',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 16),
          for (final section in _sections) ...[
            Text(section.$1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 6),
            Text(section.$2, style: const TextStyle(color: AppColors.textSecondary, height: 1.5)),
            const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}
