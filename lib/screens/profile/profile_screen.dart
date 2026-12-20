import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../services/ble_service.dart';
import '../../state/app_state.dart';
import '../../state/ble_state.dart';
import '../../theme/app_theme.dart';
import '../auth/login_screen.dart';
import '../settings/account_settings_screen.dart';
import '../settings/help_support_screen.dart';
import '../settings/notification_settings_screen.dart';
import '../settings/privacy_data_screen.dart';
import '../../utils/name_utils.dart';
import '../shell/main_shell.dart';
import '../onboarding/child_profile_setup_screen.dart';
import 'trigger_setup_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileState>();
    final device = context.watch<DeviceState>();
    final child = profile.child;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Profile', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 22)),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ChildProfileSetupScreen(editMode: true),
                      ),
                    ),
                    icon: const Icon(Icons.child_care_outlined, size: 18),
                    label: const Text('Edit child'),
                  ),
                  TextButton.icon(
                    onPressed: profile.toggleEditing,
                    icon: Icon(profile.editing ? Icons.check : Icons.edit_outlined, size: 18),
                    label: Text(profile.editing ? 'Done' : 'Edit'),
                  ),
                ],
              ),
            ],
          ),
          Expanded(
            child: ListView(
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: AppTheme.cardDecoration(),
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: const BoxDecoration(color: Color(0xFFF5A623), shape: BoxShape.circle),
                        child: const Center(child: Text('👧', style: TextStyle(fontSize: 30))),
                      ),
                      const SizedBox(height: 10),
                      Text(child.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                      Text(
                        '${child.age} years old · ${child.dob}',
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE9EAFC),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          child.diagnosis,
                          style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600, fontSize: 12),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Divider(color: AppColors.divider),
                      _InfoRow(label: 'School', value: child.school),
                      _InfoRow(label: 'Grade', value: child.grade),
                      _InfoRow(label: 'Homeroom', value: child.homeroom),
                      _InfoRow(label: 'Therapist', value: child.therapist),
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
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Care Notes', style: TextStyle(fontWeight: FontWeight.w700)),
                          if (profile.editing)
                            const Text('Editing', style: TextStyle(color: AppColors.primary, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      profile.editing
                          ? TextFormField(
                              initialValue: child.careNotes,
                              maxLines: 3,
                              onChanged: profile.updateCareNotes,
                              decoration: const InputDecoration(isDense: true),
                            )
                          : Text(
                              child.careNotes,
                              style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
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
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Sensory Triggers', style: TextStyle(fontWeight: FontWeight.w700)),
                          InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const TriggerSetupScreen()),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Text(
                                child.knownTriggers.isEmpty ? 'Set up' : 'Edit',
                                style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (child.knownTriggers.isEmpty)
                        Text(
                          'No known triggers set yet — add what tends to overwhelm '
                          '${child.name} so the Dashboard\'s suggestions can reflect it.',
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final trigger in child.knownTriggers)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE9EAFC),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  trigger,
                                  style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600, fontSize: 12),
                                ),
                              ),
                          ],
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
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Care Team', style: TextStyle(fontWeight: FontWeight.w700)),
                          if (profile.editing)
                            InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () => _showCareTeamDialog(context, profile),
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(Icons.add_circle_outline, color: AppColors.primary),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      for (int i = 0; i < child.careTeam.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: profile.editing
                                ? () => _showCareTeamDialog(context, profile, editIndex: i)
                                : null,
                            child: Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: child.careTeam[i].color,
                                  child: Text(
                                    child.careTeam[i].initials,
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(child.careTeam[i].name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                      Text(child.careTeam[i].role, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                                      if (child.careTeam[i].guardianStatus != GuardianInviteStatus.none) ...[
                                        const SizedBox(height: 4),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: child.careTeam[i].guardianStatus.color.withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                          child: Text(
                                            child.careTeam[i].guardianStatus.label,
                                            style: TextStyle(
                                              color: child.careTeam[i].guardianStatus.color,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 10,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (profile.editing)
                                  IconButton(
                                    onPressed: () => profile.removeCareTeamMember(i),
                                    icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.danger),
                                  )
                                else
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F2FC),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(Icons.call_outlined, size: 16, color: AppColors.primary),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () => _showManageDeviceSheet(context),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: AppTheme.cardDecoration(),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F2FC),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.watch_outlined, color: AppColors.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(device.deviceName, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(
                                'Model ${device.model} · Paired ${device.pairedDate}',
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('${device.batteryPercent}%', style: const TextStyle(fontSize: 12)),
                            Text(
                              device.connected ? 'Connected' : 'Offline',
                              style: TextStyle(
                                color: device.connected ? AppColors.success : AppColors.danger,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.chevron_right, color: AppColors.textSecondary, size: 20),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: AppTheme.cardDecoration(),
                  child: Column(
                    children: [
                      _SettingsRow(
                        label: 'Account Settings',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const AccountSettingsScreen()),
                        ),
                      ),
                      _SettingsRow(
                        label: 'Privacy & Data',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const PrivacyDataScreen()),
                        ),
                      ),
                      _SettingsRow(
                        label: 'Notifications',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()),
                        ),
                      ),
                      _SettingsRow(
                        label: 'Help & Support',
                        showDivider: false,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () async {
                    await context.read<AccountsState>().signOut();
                    if (!context.mounted) return;
                    context.read<AuthState>().logout();
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                      (route) => false,
                    );
                  },
                  child: const Text('Sign Out', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _careTeamColors = [
  Color(0xFF6366F1),
  Color(0xFF16A34A),
  Color(0xFFF97316),
  Color(0xFFEA580C),
  Color(0xFF0891B2),
  Color(0xFFDB2777),
];

Future<void> _showCareTeamDialog(
  BuildContext context,
  ProfileState profile, {
  int? editIndex,
}) async {
  final existing = editIndex != null ? profile.child.careTeam[editIndex] : null;
  final nameController = TextEditingController(text: existing?.name ?? '');
  final roleController = TextEditingController(text: existing?.role ?? '');
  final phoneController = TextEditingController(text: existing?.phone ?? '');
  final emailController = TextEditingController(text: existing?.email ?? '');
  bool inviteAsGuardian = existing?.guardianStatus != null &&
      existing!.guardianStatus != GuardianInviteStatus.none;
  final wasAlreadyGuardian = inviteAsGuardian;
  String? dialogError;
  bool submitting = false;
  final familyId = context.read<AuthState>().familyId;

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(existing == null ? 'Add care team member' : 'Edit care team member'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Name', isDense: true),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: roleController,
                decoration: const InputDecoration(labelText: 'Role', isDense: true),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone', isDense: true),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                enabled: existing?.guardianStatus != GuardianInviteStatus.active,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  helperText: 'Needed to invite them as a Guardian',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Invite as Guardian', style: TextStyle(fontSize: 14)),
                subtitle: Text(
                  'They set their own password and can sign in to see ${profile.child.name}\'s live dashboard',
                  style: const TextStyle(fontSize: 12),
                ),
                value: inviteAsGuardian,
                onChanged: (existing?.guardianStatus == GuardianInviteStatus.active)
                    ? null // primary/active guardians can't be revoked from here
                    : (v) => setDialogState(() => inviteAsGuardian = v),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 4),
                Text(dialogError!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: submitting
                ? null
                : () async {
                    final name = nameController.text.trim();
                    final email = emailController.text.trim();
                    if (name.isEmpty) return;

                    final isNewInvite = inviteAsGuardian && !wasAlreadyGuardian;

                    if (isNewInvite) {
                      if (email.isEmpty) {
                        setDialogState(() => dialogError = 'Enter an email to invite them.');
                        return;
                      }
                      if (familyId == null) {
                        setDialogState(() => dialogError = 'Could not send the invite — try again.');
                        return;
                      }
                      setDialogState(() {
                        submitting = true;
                        dialogError = null;
                      });
                      final accounts = Provider.of<AccountsState>(context, listen: false);
                      final outcome = await accounts.invite(name: name, email: email, familyId: familyId);
                      if (!dialogContext.mounted) return;
                      if (!outcome.success) {
                        setDialogState(() {
                          submitting = false;
                          dialogError = outcome.error ?? 'Could not send the invite.';
                        });
                        return;
                      }
                    }

                    GuardianInviteStatus status;
                    if (existing?.guardianStatus == GuardianInviteStatus.active) {
                      status = GuardianInviteStatus.active;
                    } else if (inviteAsGuardian) {
                      status = GuardianInviteStatus.pending;
                    } else {
                      status = GuardianInviteStatus.none;
                    }

                    final member = CareTeamMember(
                      id: existing?.id,
                      initials: initialsFromName(name),
                      name: name,
                      role: roleController.text.trim().isEmpty ? 'Care team' : roleController.text.trim(),
                      color: existing?.color ??
                          _careTeamColors[profile.child.careTeam.length % _careTeamColors.length],
                      phone: phoneController.text.trim(),
                      email: email,
                      guardianStatus: status,
                    );
                    if (editIndex != null) {
                      await profile.updateCareTeamMember(editIndex, member);
                    } else {
                      await profile.addCareTeamMember(member);
                    }
                    if (!dialogContext.mounted) return;
                    Navigator.of(dialogContext).pop();
                    if (isNewInvite && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Guardian invite sent to $email')),
                      );
                    }
                  },
            child: submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

/// Bottom sheet for managing the paired watch: shows live connection
/// status and lets the caregiver forget the device to re-pair a
/// replacement over Bluetooth.
void _showManageDeviceSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) => Consumer<BleState>(
      builder: (context, ble, _) {
        final connected = ble.connectionState == BleConnectionState.connected;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Manage Watch', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  ble.pairedDeviceName ?? 'CalmWatch',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(
                      connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                      size: 18,
                      color: connected ? AppColors.success : AppColors.danger,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      connected ? 'Connected over Bluetooth' : 'Not connected',
                      style: TextStyle(
                        color: connected ? AppColors.success : AppColors.danger,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.of(sheetContext).pop();
                      await context.read<BleState>().forgetDevice();
                      if (context.mounted) {
                        context.read<DeviceState>().markUnpaired();
                      }
                      if (context.mounted) {
                        // Land back on the Dashboard tab (still inside
                        // MainShell) rather than a locked pairing
                        // screen — the Dashboard shows the inline
                        // scan/connect flow and every other tab stays
                        // reachable while the new watch pairs.
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(builder: (_) => const MainShell()),
                          (route) => false,
                        );
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: const BorderSide(color: AppColors.danger),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.link_off),
                    label: const Text('Forget Device & Re-pair'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppColors.textSecondary)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final String label;
  final bool showDivider;
  final VoidCallback onTap;
  const _SettingsRow({required this.label, required this.onTap, this.showDivider = true});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                const Icon(Icons.chevron_right, color: AppColors.textSecondary),
              ],
            ),
            if (showDivider) ...[
              const SizedBox(height: 12),
              const Divider(height: 1, color: AppColors.divider),
            ],
          ],
        ),
      ),
    );
  }
}
