import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// The trigger checklist itself — grouped by category, plus a custom
/// free-text add field. Used both in Profile > Sensory Triggers (editing
/// an existing profile) and in the sign-up onboarding step (setting it
/// up for the first time), so the two stay in sync automatically.
class TriggerChecklist extends StatefulWidget {
  const TriggerChecklist({super.key});

  @override
  State<TriggerChecklist> createState() => _TriggerChecklistState();
}

class _TriggerChecklistState extends State<TriggerChecklist> {
  final _customController = TextEditingController();

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileState>();
    final selected = profile.child.knownTriggers;

    final byCategory = <String, List<SensoryTrigger>>{};
    for (final trigger in commonTriggers) {
      byCategory.putIfAbsent(trigger.category, () => []).add(trigger);
    }

    final customTriggers = selected.where((name) => !commonTriggers.any((t) => t.name == name)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final category in byCategory.keys) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              category,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.textSecondary),
            ),
          ),
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            decoration: AppTheme.cardDecoration(),
            child: Column(
              children: [
                for (final trigger in byCategory[category]!)
                  SwitchListTile(
                    title: Text(trigger.name, style: const TextStyle(fontSize: 14)),
                    value: selected.contains(trigger.name),
                    onChanged: (v) => profile.setTriggerEnabled(trigger.name, v),
                  ),
              ],
            ),
          ),
        ],
        if (customTriggers.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Custom',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.textSecondary),
            ),
          ),
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            decoration: AppTheme.cardDecoration(),
            child: Column(
              children: [
                for (final name in customTriggers)
                  ListTile(
                    title: Text(name, style: const TextStyle(fontSize: 14)),
                    trailing: IconButton(
                      icon: const Icon(Icons.close, size: 18, color: AppColors.textSecondary),
                      onPressed: () => profile.removeTrigger(name),
                    ),
                  ),
              ],
            ),
          ),
        ],
        Container(
          padding: const EdgeInsets.all(16),
          decoration: AppTheme.cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Add a custom trigger', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customController,
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: 'e.g. Fire drills',
                      ),
                      onSubmitted: (_) {
                        profile.addCustomTrigger(_customController.text);
                        _customController.clear();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () {
                      profile.addCustomTrigger(_customController.text);
                      _customController.clear();
                    },
                    icon: const Icon(Icons.add_circle, color: AppColors.primary),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
