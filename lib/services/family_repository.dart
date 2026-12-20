import 'package:cloud_firestore/cloud_firestore.dart';

/// Everything that talks to Cloud Firestore for one family's data lives
/// here, so the ChangeNotifiers in state/app_state.dart stay UI-shaped
/// (fields + notifyListeners) instead of scattering Firestore calls
/// across the app. One instance is created per signed-in family and
/// handed to DeviceState/ProfileState/NotificationsState/SettingsState
/// via their `attach(repo)` method.
class FamilyRepository {
  FamilyRepository(this.familyId);

  final String familyId;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get _familyDoc =>
      _db.collection('families').doc(familyId);

  CollectionReference<Map<String, dynamic>> get _careTeam =>
      _familyDoc.collection('careTeam');

  CollectionReference<Map<String, dynamic>> get _notifications =>
      _familyDoc.collection('notifications');

  CollectionReference<Map<String, dynamic>> get _vitalsHistory =>
      _familyDoc.collection('vitalsHistory');

  DocumentReference<Map<String, dynamic>> get _vitalsCurrent =>
      _familyDoc.collection('vitals').doc('current');

  // ---------------------------------------------------------------------
  // Family / child profile
  // ---------------------------------------------------------------------

  Stream<DocumentSnapshot<Map<String, dynamic>>> familyStream() =>
      _familyDoc.snapshots();

  Future<void> updateChild(Map<String, dynamic> childFields) {
    final update = <String, dynamic>{
      for (final entry in childFields.entries) 'child.${entry.key}': entry.value,
    };
    return _familyDoc.update(update);
  }

  Future<void> updateSettings(Map<String, dynamic> settingsFields) {
    final update = <String, dynamic>{
      for (final entry in settingsFields.entries) 'settings.${entry.key}': entry.value,
    };
    return _familyDoc.update(update);
  }

  Future<void> updateDeviceInfo(Map<String, dynamic> deviceFields) {
    final update = <String, dynamic>{
      for (final entry in deviceFields.entries) 'device.${entry.key}': entry.value,
    };
    return _familyDoc.update(update);
  }

  // ---------------------------------------------------------------------
  // Care team
  // ---------------------------------------------------------------------

  Stream<QuerySnapshot<Map<String, dynamic>>> careTeamStream() =>
      _careTeam.orderBy('order').snapshots();

  Future<String> addCareTeamMember(Map<String, dynamic> member, int order) async {
    final doc = await _careTeam.add({...member, 'order': order});
    return doc.id;
  }

  Future<void> updateCareTeamMember(String id, Map<String, dynamic> member) =>
      _careTeam.doc(id).set(member, SetOptions(merge: true));

  Future<void> removeCareTeamMember(String id) => _careTeam.doc(id).delete();

  // ---------------------------------------------------------------------
  // Vitals / stress state (fed by the watch's BLE stream today; ready
  // for the firmware's own Wi-Fi → Firestore writes once that ships)
  // ---------------------------------------------------------------------

  Stream<DocumentSnapshot<Map<String, dynamic>>> vitalsCurrentStream() =>
      _vitalsCurrent.snapshots();

  Future<void> pushCurrentVitals(Map<String, dynamic> data) =>
      _vitalsCurrent.set({...data, 'updatedAt': FieldValue.serverTimestamp()});

  Future<void> appendVitalsHistory(Map<String, dynamic> data) =>
      _vitalsHistory.add({...data, 'timestamp': FieldValue.serverTimestamp()});

  Stream<QuerySnapshot<Map<String, dynamic>>> vitalsHistoryStream({int limit = 50}) =>
      _vitalsHistory.orderBy('timestamp', descending: true).limit(limit).snapshots();

  // ---------------------------------------------------------------------
  // Notifications
  // ---------------------------------------------------------------------

  Stream<QuerySnapshot<Map<String, dynamic>>> notificationsStream({int limit = 100}) =>
      _notifications.orderBy('timestamp', descending: true).limit(limit).snapshots();

  Future<void> addNotification(Map<String, dynamic> data) =>
      _notifications.add({...data, 'timestamp': FieldValue.serverTimestamp()});

  Future<void> markNotificationRead(String id) =>
      _notifications.doc(id).update({'unread': false});

  Future<void> markAllNotificationsRead() async {
    final snap = await _notifications.where('unread', isEqualTo: true).get();
    final batch = _db.batch();
    for (final doc in snap.docs) {
      batch.update(doc.reference, {'unread': false});
    }
    await batch.commit();
  }

  // ---------------------------------------------------------------------
  // Family creation / seeding (called once, right after sign-up)
  // ---------------------------------------------------------------------

  static Future<String> createFamily({
    required String ownerUid,
    required Map<String, dynamic> child,
    required Map<String, dynamic> settings,
  }) async {
    final db = FirebaseFirestore.instance;
    final doc = await db.collection('families').add({
      'ownerUid': ownerUid,
      'child': child,
      'settings': settings,
      'device': {
        'deviceName': 'CalmWatch',
        'model': 'CW-3',
        'pairedDate': '',
      },
      'createdAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  static Future<void> seedWelcomeNotification(String familyId, String childName) {
    final db = FirebaseFirestore.instance;
    return db
        .collection('families')
        .doc(familyId)
        .collection('notifications')
        .add({
      'type': 'summary',
      'title': 'Welcome to CalmWatch',
      'description':
          '$childName\'s account is set up. Pair the watch to start live monitoring.',
      'unread': true,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }
}
