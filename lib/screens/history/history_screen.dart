import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../services/family_repository.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';

/// Real history now, backed by each family's `vitalsHistory` collection
/// in Firestore (one entry per stress-state change, written by
/// DeviceState._syncToCloud). Falls back to the notification feed's
/// stress alerts for a brand-new account that has no readings yet, so
/// the tab isn't empty before the watch has streamed anything.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final familyId = context.watch<AuthState>().familyId;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          const Text('History', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 22)),
          const SizedBox(height: 16),
          Expanded(
            child: familyId == null
                ? const _NotificationsFallbackList()
                : _VitalsHistoryList(familyId: familyId),
          ),
        ],
      ),
    );
  }
}

class _VitalsHistoryList extends StatelessWidget {
  final String familyId;
  const _VitalsHistoryList({required this.familyId});

  @override
  Widget build(BuildContext context) {
    final repo = FamilyRepository(familyId);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: repo.vitalsHistoryStream(limit: 50),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty) {
          // Nothing streamed from the watch yet — show today's stress
          // alerts from Notifications instead of an empty screen.
          return const _NotificationsFallbackList();
        }
        return ListView.separated(
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final data = docs[i].data();
            final state = stressStateFromName(data['state'] as String?) ?? StressState.calm;
            final ts = data['timestamp'];
            final timeLabel = ts is Timestamp ? _formatTime(ts.toDate()) : '—';
            final score = (data['stressScore'] as num?)?.toInt() ?? 0;
            return _HistoryTile(
              state: state,
              title: state.label,
              subtitle: '$timeLabel · Stress score $score',
            );
          },
        );
      },
    );
  }

  String _formatTime(DateTime d) {
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final period = d.hour >= 12 ? 'pm' : 'am';
    return '$hour:${d.minute.toString().padLeft(2, '0')} $period';
  }
}

class _NotificationsFallbackList extends StatelessWidget {
  const _NotificationsFallbackList();

  @override
  Widget build(BuildContext context) {
    final notifications = context.watch<NotificationsState>().items;
    final stressEvents = notifications.where((n) => n.state != null).toList();

    if (stressEvents.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No stress readings yet. Once the watch is paired and streaming, '
            'each state change will show up here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
        ),
      );
    }

    return ListView.separated(
      itemCount: stressEvents.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final event = stressEvents[i];
        return _HistoryTile(
          state: event.state!,
          title: event.title,
          subtitle: event.description,
          trailing: event.timeAgo,
        );
      },
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final StressState state;
  final String title;
  final String subtitle;
  final String? trailing;
  const _HistoryTile({required this.state, required this.title, required this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.cardDecoration(),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: state.lightBg, shape: BoxShape.circle),
            child: Center(child: Text(state.emoji, style: const TextStyle(fontSize: 18))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              ],
            ),
          ),
          if (trailing != null)
            Text(trailing!, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ],
      ),
    );
  }
}
