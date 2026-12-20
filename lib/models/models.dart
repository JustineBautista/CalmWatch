import 'package:flutter/material.dart';

/// The four sensory/stress states CalmWatch classifies.
enum StressState { calm, mild, elevated, overwhelmed }

extension StressStateX on StressState {
  String get label {
    switch (this) {
      case StressState.calm:
        return 'Calm';
      case StressState.mild:
        return 'Mild';
      case StressState.elevated:
        return 'Elevated';
      case StressState.overwhelmed:
        return 'Overwhelmed';
    }
  }

  String get emoji {
    switch (this) {
      case StressState.calm:
        return '😌';
      case StressState.mild:
        return '😟';
      case StressState.elevated:
        return '😦';
      case StressState.overwhelmed:
        return '😣';
    }
  }

  Color get color {
    switch (this) {
      case StressState.calm:
        return const Color(0xFF22C55E);
      case StressState.mild:
        return const Color(0xFFEAB308);
      case StressState.elevated:
        return const Color(0xFFF97316);
      case StressState.overwhelmed:
        return const Color(0xFFEF4444);
    }
  }

  Color get lightBg {
    switch (this) {
      case StressState.calm:
        return const Color(0xFFE6F9EF);
      case StressState.mild:
        return const Color(0xFFFCF3D6);
      case StressState.elevated:
        return const Color(0xFFFDEADA);
      case StressState.overwhelmed:
        return const Color(0xFFFCE3E3);
    }
  }

  /// Suggested-intervention copy shown on the dashboard card.
  String interventionText(String childName) {
    switch (this) {
      case StressState.calm:
        return '$childName is calm and regulated. No intervention needed. '
            'Continue current routine.';
      case StressState.mild:
        return '$childName shows mild signs of stress. Offer a quiet '
            'activity or a short break if one is available.';
      case StressState.elevated:
        return '$childName\'s stress is elevated. Consider the pressure '
            'vest or moving to a quieter space now.';
      case StressState.overwhelmed:
        return '$childName is overwhelmed. Move to the quiet zone and '
            'start the calming routine immediately.';
    }
  }
}

/// Parses a Firestore-stored enum name (`StressState.calm.name` etc.)
/// back into the enum. Returns null on anything unrecognized so callers
/// can fall back to the current value instead of crashing on bad data.
StressState? stressStateFromName(String? name) {
  if (name == null) return null;
  for (final value in StressState.values) {
    if (value.name == name) return value;
  }
  return null;
}

/// Maps the watch's 0–100 stress score to a state. The bands match the
/// firmware's alert thresholds (see ble_protocol_spec.md §3.3).
StressState stressStateForScore(int score) {
  if (score >= 75) return StressState.overwhelmed;
  if (score >= 50) return StressState.elevated;
  if (score >= 25) return StressState.mild;
  return StressState.calm;
}

enum MotionLevel { low, moderate, high, veryHigh }

MotionLevel? motionLevelFromName(String? name) {
  if (name == null) return null;
  for (final value in MotionLevel.values) {
    if (value.name == name) return value;
  }
  return null;
}

extension MotionLevelX on MotionLevel {
  String get label {
    switch (this) {
      case MotionLevel.low:
        return 'Low';
      case MotionLevel.moderate:
        return 'Moderate';
      case MotionLevel.high:
        return 'High';
      case MotionLevel.veryHigh:
        return 'Very high';
    }
  }
}

/// One point-in-time reading from the wearable.
class VitalsSnapshot {
  final int heartRate; // bpm
  final int hrv; // ms
  final double gsr; // µS
  final MotionLevel motion;

  const VitalsSnapshot({
    required this.heartRate,
    required this.hrv,
    required this.gsr,
    required this.motion,
  });
}

/// Whether a Care Team entry also has (or has been offered) app login
/// access as a Guardian. Only Guardians can sign in — teachers/therapists
/// listed on the Care Team are just contacts unless explicitly invited.
enum GuardianInviteStatus { none, pending, active }

extension GuardianInviteStatusX on GuardianInviteStatus {
  String get label {
    switch (this) {
      case GuardianInviteStatus.none:
        return '';
      case GuardianInviteStatus.pending:
        return 'Invite pending';
      case GuardianInviteStatus.active:
        return 'Guardian access';
    }
  }

  Color get color {
    switch (this) {
      case GuardianInviteStatus.none:
        return Colors.transparent;
      case GuardianInviteStatus.pending:
        return const Color(0xFFEAB308);
      case GuardianInviteStatus.active:
        return const Color(0xFF22C55E);
    }
  }
}

GuardianInviteStatus guardianInviteStatusFromName(String? name) {
  for (final value in GuardianInviteStatus.values) {
    if (value.name == name) return value;
  }
  return GuardianInviteStatus.none;
}

class CareTeamMember {
  /// Firestore document id — null for a member that hasn't been saved
  /// yet (e.g. mid-edit in the Care Team dialog before "Save" is tapped).
  final String? id;
  final String initials;
  final String name;
  final String role;
  final Color color;
  final String phone;
  final String email;
  final GuardianInviteStatus guardianStatus;

  const CareTeamMember({
    this.id,
    required this.initials,
    required this.name,
    required this.role,
    required this.color,
    required this.phone,
    this.email = '',
    this.guardianStatus = GuardianInviteStatus.none,
  });

  factory CareTeamMember.fromMap(String id, Map<String, dynamic> map) => CareTeamMember(
        id: id,
        initials: map['initials'] as String? ?? '',
        name: map['name'] as String? ?? '',
        role: map['role'] as String? ?? '',
        color: Color((map['colorValue'] as num?)?.toInt() ?? 0xFF6366F1),
        phone: map['phone'] as String? ?? '',
        email: map['email'] as String? ?? '',
        guardianStatus: guardianInviteStatusFromName(map['guardianStatus'] as String?),
      );

  Map<String, dynamic> toMap() => {
        'initials': initials,
        'name': name,
        'role': role,
        'colorValue': color.toARGB32(),
        'phone': phone,
        'email': email,
        'guardianStatus': guardianStatus.name,
      };
}

/// A known sensory/environmental trigger for the child. [isCustom] just
/// controls whether it can be freely deleted (custom ones can; the
/// built-in catalog entries can always be re-added from the checklist).
class SensoryTrigger {
  final String name;
  final String category;
  final bool isCustom;

  const SensoryTrigger({
    required this.name,
    required this.category,
    this.isCustom = false,
  });
}

/// Starter catalog shown as a checklist in Trigger Setup. Guardians can
/// also add their own free-text triggers on top of this.
const List<SensoryTrigger> commonTriggers = [
  SensoryTrigger(name: 'Loud or sudden noises', category: 'Auditory'),
  SensoryTrigger(name: 'Crowded spaces', category: 'Environment'),
  SensoryTrigger(name: 'Bright or flickering lights', category: 'Visual'),
  SensoryTrigger(name: 'Unexpected transitions', category: 'Routine'),
  SensoryTrigger(name: 'Changes in routine', category: 'Routine'),
  SensoryTrigger(name: 'Certain textures or clothing', category: 'Tactile'),
  SensoryTrigger(name: 'Being touched unexpectedly', category: 'Tactile'),
  SensoryTrigger(name: 'Strong smells', category: 'Olfactory'),
  SensoryTrigger(name: 'New or unfamiliar people', category: 'Social'),
  SensoryTrigger(name: 'Time pressure or being rushed', category: 'Routine'),
];

class ChildProfile {
  final String name;
  final int age;
  final String dob;
  final String diagnosis;
  final String school;
  final String grade;
  final String homeroom;
  final String therapist;
  String careNotes;
  final List<CareTeamMember> careTeam;
  final List<String> knownTriggers;

  ChildProfile({
    required this.name,
    required this.age,
    required this.dob,
    required this.diagnosis,
    required this.school,
    required this.grade,
    required this.homeroom,
    required this.therapist,
    required this.careNotes,
    required this.careTeam,
    List<String>? knownTriggers,
  }) : knownTriggers = knownTriggers ?? [];
}

enum NotificationType { stressAlert, caregiverNote, deviceStatus, summary }

class NotificationItem {
  final String id;
  final NotificationType type;
  final String title;
  final String timeAgo;
  final String description;
  bool unread;
  final StressState? state;

  NotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.timeAgo,
    required this.description,
    this.unread = true,
    this.state,
  });
}
