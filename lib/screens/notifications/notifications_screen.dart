import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final notifications = context.watch<NotificationsState>();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Notifications', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 22)),
              TextButton(
                onPressed: notifications.markAllRead,
                child: const Text('Mark all read'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              itemCount: notifications.items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) => _NotificationTile(item: notifications.items[i]),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final NotificationItem item;
  const _NotificationTile({required this.item});

  Widget _leadingIcon() {
    switch (item.type) {
      case NotificationType.stressAlert:
        final state = item.state!;
        return CircleAvatar(
          backgroundColor: state.lightBg,
          child: Text(state.emoji, style: const TextStyle(fontSize: 16)),
        );
      case NotificationType.caregiverNote:
        return const CircleAvatar(
          backgroundColor: Color(0xFFE9EAFC),
          child: Icon(Icons.person_outline, color: AppColors.primary, size: 18),
        );
      case NotificationType.deviceStatus:
        return const CircleAvatar(
          backgroundColor: Color(0xFFFCF3D6),
          child: Icon(Icons.battery_alert_outlined, color: Color(0xFFEAB308), size: 18),
        );
      case NotificationType.summary:
        return const CircleAvatar(
          backgroundColor: Color(0xFFE6F9EF),
          child: Icon(Icons.bar_chart_rounded, color: Color(0xFF22C55E), size: 18),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.cardDecoration(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _leadingIcon(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (item.unread) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    Text(item.timeAgo, style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  item.description,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.3),
                ),
                if (item.state != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: item.state!.lightBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${item.state!.emoji} ${item.state!.label}',
                      style: TextStyle(color: item.state!.color, fontWeight: FontWeight.w600, fontSize: 11),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
