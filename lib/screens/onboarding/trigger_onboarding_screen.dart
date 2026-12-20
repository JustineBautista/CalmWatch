import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/trigger_checklist.dart';

/// Collects the child's sensory triggers after their profile is set up
/// and before the guardian creates an account.
class TriggerOnboardingScreen extends StatelessWidget {
  const TriggerOnboardingScreen({super.key});

  void _continue(BuildContext context) {
    Navigator.of(context).pop(true);
  }

  void _skip(BuildContext context) {
    context.read<ProfileState>().clearTriggers();
    _continue(context);
  }

  @override
  Widget build(BuildContext context) {
    final childName = context.watch<ProfileState>().child.name;

    return Scaffold(
      appBar: AppBar(title: const Text('Before you sign up')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    'What can overwhelm $childName?',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Answering this now means the trigger profile is ready before your '
                    'account even exists. This helps CalmWatch surface the right '
                    'suggestions when an alert comes in — you can always change it '
                    'later from Profile > Sensory Triggers, or skip it for now.',
                    style: TextStyle(color: AppColors.textSecondary, height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  const TriggerChecklist(),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.divider)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ElevatedButton(
                    onPressed: () => _continue(context),
                    child: const Text('Finish setup'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => _skip(context),
                    child: const Text('Skip for now'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
