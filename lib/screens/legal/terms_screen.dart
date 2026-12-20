import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

/// Generic starter terms — reasonable enough to ship with, but have an
/// actual lawyer review before this handles real children's health data
/// at scale. Update the bracketed placeholders first.
class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  static const _sections = [
    (
      '1. Acceptance of terms',
      'By creating a Guardian account or signing in, you agree to these Terms of '
          'Service. If you\'re invited by another Guardian, accepting that invite '
          'means you agree too. If you don\'t agree, don\'t use the app.',
    ),
    (
      '2. Who can use CalmWatch',
      'CalmWatch accounts are for adult Guardians — parents, caregivers, teachers, '
          'and therapists — supporting a monitored child. The app is not intended '
          'for use by children, and child profiles are managed by their Guardians.',
    ),
    (
      '3. What CalmWatch does',
      'CalmWatch reads sensor data from a paired wearable device to estimate '
          'stress and sensory-overload states, and shares that information with '
          'the Guardians and care-team members you\'ve added. It is a monitoring '
          'aid, not a medical device, and does not diagnose or treat any '
          'condition.',
    ),
    (
      '4. Your responsibilities',
      'You\'re responsible for keeping your login credentials secure, for the '
          'accuracy of information you enter about the monitored child, and for '
          'deciding who you invite onto the Care Team. Don\'t use the app for '
          'anything unlawful or to monitor someone without appropriate '
          'authorization to do so.',
    ),
    (
      '5. Data and third parties',
      'CalmWatch data is shared only with Guardians and Care Team members you '
          'explicitly add. See our Privacy Policy for details on what\'s collected '
          'and how it\'s used.',
    ),
    (
      '6. Availability and accuracy',
      'We aim for CalmWatch to be reliable, but sensor readings, connectivity, '
          'and alerts can fail or lag — especially if the watch is out of range, '
          'uncharged, or offline. Don\'t rely on CalmWatch as your only safety '
          'measure for a child in crisis.',
    ),
    (
      '7. Changes',
      'We may update these terms as the app evolves. Continued use after an '
          'update means you accept the revised terms.',
    ),
    (
      '8. Contact',
      'Questions about these terms can be sent to [support@calmwatch.app].',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Terms of Service')),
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
