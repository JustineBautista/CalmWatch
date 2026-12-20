import 'package:cloud_firestore/cloud_firestore.dart';

/// A watch that has been paired to a signed-in account.
class PairedDevice {
  final String id;
  final String name;
  final DateTime? pairedAt;
  const PairedDevice({required this.id, required this.name, this.pairedAt});
}

/// Stores the paired watch under the signed-in user's own
/// `users/{uid}` document as `pairedDevice: {id, name, pairedAt}`.
///
/// That document is already readable/writable by its owner under the
/// existing firestore.rules, so no rule changes are needed. This class
/// only talks to Firestore — all Bluetooth logic lives in BleService.
class DevicePairingRepository {
  DevicePairingRepository({FirebaseFirestore? firestore}) : _dbOverride = firestore;

  final FirebaseFirestore? _dbOverride;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  Future<PairedDevice?> load(String uid) async {
    final snap = await _userDoc(uid).get();
    final raw = snap.data()?['pairedDevice'];
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || id.isEmpty) return null;
    final name = raw['name'];
    final ts = raw['pairedAt'];
    return PairedDevice(
      id: id,
      name: name is String && name.isNotEmpty ? name : 'CalmWatch',
      pairedAt: ts is Timestamp ? ts.toDate() : null,
    );
  }

  Future<void> save(String uid, {required String id, required String name}) {
    return _userDoc(uid).set({
      'pairedDevice': {
        'id': id,
        'name': name,
        'pairedAt': FieldValue.serverTimestamp(),
      },
    }, SetOptions(merge: true));
  }

  /// Updates the phone-specific BLE id while preserving the stable device
  /// name and original pairing timestamp.
  Future<void> updateId(String uid, String id) {
    return _userDoc(uid).set({
      'pairedDevice': {'id': id},
    }, SetOptions(merge: true));
  }

  Future<void> clear(String uid) {
    return _userDoc(uid).set({
      'pairedDevice': FieldValue.delete(),
    }, SetOptions(merge: true));
  }
}
