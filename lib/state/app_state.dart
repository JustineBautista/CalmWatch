import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/auth_repository.dart';
import '../services/ble_protocol.dart';
import '../services/ble_service.dart';
import '../services/family_repository.dart';
import 'ble_state.dart';

/// Holds everything about the paired wearable + the monitored child's
/// live vitals. Connection and battery come from [BleService] over
/// Bluetooth; stress-state readings are additionally mirrored to
/// Firestore (via [attach]) so any other signed-in Guardian's phone —
/// or a future Wi-Fi-connected firmware build — sees the same live
/// state instead of only the phone physically paired over BLE.
class DeviceState extends ChangeNotifier {
  bool connected = false;
  bool isPaired = false;
  int batteryPercent = 0;
  String deviceName = 'CalmWatch';
  final String model = 'CW-3';
  String pairedDate = 'Oct 2024';
  /// Kept in sync with the real child profile (see AuthState.linkStates).
  String childName = 'Your child';

  DateTime lastUpdated = DateTime.now();
  DateTime lastSeen = DateTime.now();

  StressState currentState = StressState.calm;
  int stressScore = 19;
  int durationMinutes = 14;
  VitalsSnapshot vitals = const VitalsSnapshot(
    heartRate: 68,
    hrv: 58,
    gsr: 0.3,
    motion: MotionLevel.low,
  );

  /// Normalized (0..1) stress intensity samples for the last 6 hours,
  /// oldest first. Used to draw the trend chart.
  List<double> trend = const [0.15, 0.22, 0.18, 0.30, 0.20, 0.16, 0.19];

  /// Minutes since the watch's current auto-alert began (0 = none).
  int alertMinutes = 0;

  /// Skin-contact / sensor validity reported by the watch's live vitals, so
  /// the UI can say "put the watch on" instead of showing a fake 0 bpm.
  bool ppgContact = false;
  bool gsrValid = false;

  /// When the last live reading arrived over Bluetooth (null = never).
  DateTime? lastLiveReadingAt;

  /// True while real readings are flowing from the watch.
  bool get isLive =>
      connected &&
      lastLiveReadingAt != null &&
      DateTime.now().difference(lastLiveReadingAt!) < const Duration(seconds: 15);

  bool _reconnecting = false;
  bool get reconnecting => _reconnecting;

  StreamSubscription<BleConnectionState>? _connSub;
  StreamSubscription<WatchStatusPayload>? _statusSub;
  StreamSubscription<WatchVitalsPayload>? _liveSub;

  // Cloud-sync throttles for live readings (see _onLiveVitals).
  DateTime _lastLivePush = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastTrendSample = DateTime.fromMillisecondsSinceEpoch(0);
  bool _firstLiveOfSession = true;

  FamilyRepository? _repo;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _vitalsSub;
  bool _applyingRemote = false;

  /// Subscribe to BLE connection/status so the dashboard reflects the
  /// real watch instead of the old mock "always connected" flag.
  Future<void> init() async {
    final ble = BleService.instance;
    final id = await ble.loadPairedDeviceId();
    final name = await ble.loadPairedDeviceName();
    isPaired = id != null;
    if (name != null && name.isNotEmpty) deviceName = name;
    connected = ble.lastConnectionState == BleConnectionState.connected;
    _reconnecting =
        ble.lastConnectionState == BleConnectionState.connecting;

    _connSub = ble.connectionState.listen((state) {
      final nowConnected = state == BleConnectionState.connected;
      connected = nowConnected;
      if (nowConnected) {
        _reconnecting = false;
        lastUpdated = DateTime.now();
      } else {
        lastSeen = DateTime.now();
        if (state == BleConnectionState.connecting) {
          _reconnecting = true;
        } else if (state == BleConnectionState.disconnected ||
            state == BleConnectionState.failed) {
          _reconnecting = false;
        }
      }
      notifyListeners();
    });

    _statusSub = ble.watchStatus.listen((status) {
      batteryPercent = status.batteryLevel;
      lastUpdated = DateTime.now();
      notifyListeners();
    });

    // v1.1 watches stream real readings; older ones simply never emit.
    _liveSub = ble.watchVitals.listen(_onLiveVitals);

    notifyListeners();
  }

  /// Applies a real reading from the watch, then mirrors it to Firestore
  /// using the same document shape as before (state, stressScore, vitals,
  /// trend) — throttled so a 2-second stream doesn't become 2-second writes.
  void _onLiveVitals(WatchVitalsPayload p) {
    final now = DateTime.now();
    final previousState = currentState;

    stressScore = p.stressScore;
    currentState = stressStateForScore(p.stressScore);
    alertMinutes = p.alertMinutes;
    durationMinutes = p.alertMinutes;
    ppgContact = p.ppgContact;
    gsrValid = p.gsrValid;
    vitals = VitalsSnapshot(
      heartRate: p.heartRate,
      hrv: p.hrv,
      gsr: p.gsr,
      motion: p.motion,
    );
    lastLiveReadingAt = now;
    lastUpdated = now;

    // One trend point a minute, newest last, capped so the chart stays readable.
    if (now.difference(_lastTrendSample) >= const Duration(minutes: 1)) {
      _lastTrendSample = now;
      final next = [...trend, (p.stressScore / 100.0).clamp(0.0, 1.0)];
      trend = next.length > 12 ? next.sublist(next.length - 12) : next;
    }

    notifyListeners();
    _syncLive(stateChanged: previousState != currentState, now: now);
  }

  void _syncLive({required bool stateChanged, required DateTime now}) {
    final repo = _repo;
    if (repo == null) return;

    final due = stateChanged ||
        _firstLiveOfSession ||
        now.difference(_lastLivePush) >= const Duration(seconds: 10);
    if (!due) return;
    _lastLivePush = now;

    final data = _cloudPayload();
    repo.pushCurrentVitals(data);

    // History keeps its existing meaning: one entry per state change (plus
    // the first reading of a session so a new account isn't empty).
    if (stateChanged || _firstLiveOfSession) repo.appendVitalsHistory(data);
    _firstLiveOfSession = false;

    if (stateChanged &&
        (currentState == StressState.elevated ||
            currentState == StressState.overwhelmed)) {
      repo.addNotification(_alertNotification());
    }
  }

  /// Starts mirroring this family's live vitals to/from Firestore. Call
  /// once a Guardian's familyId is known (right after sign-in).
  void attach(FamilyRepository repo) {
    _repo = repo;
    _firstLiveOfSession = true;
    _vitalsSub?.cancel();
    _vitalsSub = repo.vitalsCurrentStream().listen((snap) {
      final data = snap.data();
      if (data == null) return;
      _applyingRemote = true;
      currentState = stressStateFromName(data['state'] as String?) ?? currentState;
      stressScore = (data['stressScore'] as num?)?.toInt() ?? stressScore;
      durationMinutes = (data['durationMinutes'] as num?)?.toInt() ?? durationMinutes;
      final v = data['vitals'] as Map<String, dynamic>?;
      if (v != null) {
        vitals = VitalsSnapshot(
          heartRate: (v['heartRate'] as num?)?.toInt() ?? vitals.heartRate,
          hrv: (v['hrv'] as num?)?.toInt() ?? vitals.hrv,
          gsr: (v['gsr'] as num?)?.toDouble() ?? vitals.gsr,
          motion: motionLevelFromName(v['motion'] as String?) ?? vitals.motion,
        );
      }
      final t = data['trend'] as List?;
      if (t != null) trend = t.map((e) => (e as num).toDouble()).toList();
      lastUpdated = DateTime.now();
      notifyListeners();
      _applyingRemote = false;
    });
    repo.updateDeviceInfo({
      'deviceName': deviceName,
      'model': model,
      'pairedDate': pairedDate,
    });
  }

  /// Demo helper: long-press the state ring to cycle through the four
  /// states so the UI can be reviewed without live sensor data. Wire
  /// [_applyState] up to your real data source instead of calling this.
  void cycleDemoState() {
    const order = [
      StressState.calm,
      StressState.mild,
      StressState.elevated,
      StressState.overwhelmed,
    ];
    final next = order[(order.indexOf(currentState) + 1) % order.length];
    _applyState(next);
  }

  void _applyState(StressState state) {
    currentState = state;
    lastUpdated = DateTime.now();
    switch (state) {
      case StressState.calm:
        stressScore = 19;
        vitals = const VitalsSnapshot(heartRate: 68, hrv: 58, gsr: 0.3, motion: MotionLevel.low);
        trend = [0.15, 0.22, 0.18, 0.30, 0.20, 0.16, 0.19];
        break;
      case StressState.mild:
        stressScore = 40;
        vitals = const VitalsSnapshot(heartRate: 78, hrv: 44, gsr: 0.7, motion: MotionLevel.moderate);
        trend = [0.20, 0.25, 0.30, 0.28, 0.35, 0.38, 0.40];
        break;
      case StressState.elevated:
        stressScore = 62;
        vitals = const VitalsSnapshot(heartRate: 96, hrv: 30, gsr: 1.5, motion: MotionLevel.high);
        trend = [0.30, 0.35, 0.40, 0.50, 0.55, 0.58, 0.62];
        break;
      case StressState.overwhelmed:
        stressScore = 94;
        vitals = const VitalsSnapshot(heartRate: 118, hrv: 16, gsr: 2.9, motion: MotionLevel.veryHigh);
        trend = [0.40, 0.55, 0.65, 0.75, 0.85, 0.90, 0.94];
        break;
    }
    notifyListeners();
    if (!_applyingRemote) _syncToCloud();
  }

  Map<String, dynamic> _cloudPayload() => {
        'state': currentState.name,
        'stressScore': stressScore,
        'durationMinutes': durationMinutes,
        'vitals': {
          'heartRate': vitals.heartRate,
          'hrv': vitals.hrv,
          'gsr': vitals.gsr,
          'motion': vitals.motion.name,
        },
        'trend': trend,
      };

  Map<String, dynamic> _alertNotification() => {
        'type': 'stressAlert',
        'title': currentState == StressState.overwhelmed ? '$childName overwhelmed' : 'Stress elevated',
        'description': '${TimeOfDay.fromDateTime(DateTime.now()).format24Hour()} · '
            'Peak stress $stressScore',
        'unread': true,
        'state': currentState.name,
      };

  void _syncToCloud() {
    final repo = _repo;
    if (repo == null) return;
    final data = _cloudPayload();
    repo.pushCurrentVitals(data);
    repo.appendVitalsHistory(data);
    if (currentState == StressState.elevated || currentState == StressState.overwhelmed) {
      repo.addNotification(_alertNotification());
    }
  }

  void setConnected(bool value) {
    connected = value;
    if (!value) lastSeen = DateTime.now();
    notifyListeners();
  }

  /// Called once pairing actually succeeds. After this, logins skip
  /// straight to the main app instead of re-pairing.
  void markPaired({String? name}) {
    isPaired = true;
    if (name != null && name.isNotEmpty) deviceName = name;
    pairedDate = _formatPairedDate(DateTime.now());
    notifyListeners();
    _repo?.updateDeviceInfo({'deviceName': deviceName, 'pairedDate': pairedDate});
  }

  void markUnpaired() {
    isPaired = false;
    connected = false;
    notifyListeners();
  }

  void detach() {
    _vitalsSub?.cancel();
    _vitalsSub = null;
    _repo = null;
    _applyingRemote = false;
  }

  Future<void> retryConnection() async {
    final ble = BleService.instance;
    final id = await ble.loadPairedDeviceId();
    if (id == null || _reconnecting) return;
    _reconnecting = true;
    notifyListeners();
    ble.connectToDevice(id);
  }

  String _formatPairedDate(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[d.month - 1]} ${d.year}';
  }

  @override
  void dispose() {
    _connSub?.cancel();
    _statusSub?.cancel();
    _liveSub?.cancel();
    _vitalsSub?.cancel();
    super.dispose();
  }
}

extension _TimeOfDayFormat on TimeOfDay {
  String format24Hour() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

class NotificationsState extends ChangeNotifier {
  List<NotificationItem> items = [];

  FamilyRepository? _repo;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;

  int get unreadCount => items.where((n) => n.unread).length;

  void attach(FamilyRepository repo) {
    _repo = repo;
    _sub?.cancel();
    _sub = repo.notificationsStream().listen((snap) {
      items = snap.docs.map(_fromDoc).toList();
      notifyListeners();
    });
  }

  NotificationItem _fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    return NotificationItem(
      id: doc.id,
      type: NotificationType.values.firstWhere(
        (t) => t.name == data['type'],
        orElse: () => NotificationType.summary,
      ),
      title: data['title'] as String? ?? '',
      timeAgo: _timeAgo(data['timestamp']),
      description: data['description'] as String? ?? '',
      unread: data['unread'] as bool? ?? false,
      state: stressStateFromName(data['state'] as String?),
    );
  }

  String _timeAgo(dynamic timestamp) {
    if (timestamp is! Timestamp) return 'Just now';
    final diff = DateTime.now().difference(timestamp.toDate());
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  void markAllRead() {
    for (final n in items) {
      n.unread = false;
    }
    notifyListeners();
    _repo?.markAllNotificationsRead();
  }

  void detach() {
    _sub?.cancel();
    _sub = null;
    _repo = null;
    items = [];
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

ChildProfile _defaultChildProfile() => ChildProfile(
      name: 'Emma Chen',
      age: 8,
      dob: 'Mar 14, 2016',
      diagnosis: 'Autism Spectrum Disorder · Level 2',
      school: 'Lincoln Elementary',
      grade: '3rd Grade',
      homeroom: 'Ms. Ana Johnson',
      therapist: 'Dr. Kenji Park',
      careNotes: 'Sensitive to transitions and crowded spaces. Responds well to '
          'pressure vests and quiet time.',
      careTeam: const [],
      knownTriggers: const ['Unexpected transitions', 'Crowded spaces'],
    );

class ProfileState extends ChangeNotifier {
  bool editing = false;

  ChildProfile child = _defaultChildProfile();

  FamilyRepository? _repo;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _familySub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _careTeamSub;
  Map<String, dynamic>? _childMap;
  List<CareTeamMember> _careTeam = const [];

  /// Starts syncing this family's profile + care team with Firestore.
  /// Until this is called, [child] shows starter/demo data only.
  void attach(FamilyRepository repo) {
    _repo = repo;
    _familySub?.cancel();
    _careTeamSub?.cancel();
    _familySub = repo.familyStream().listen((snap) {
      final data = snap.data()?['child'] as Map<String, dynamic>?;
      if (data == null) return;
      _childMap = data;
      _rebuild();
    });
    _careTeamSub = repo.careTeamStream().listen((snap) {
      _careTeam = snap.docs.map((d) => CareTeamMember.fromMap(d.id, d.data())).toList();
      _rebuild();
    });
  }

  void _rebuild() {
    final m = _childMap;
    if (m == null) return;
    child = ChildProfile(
      name: m['name'] as String? ?? child.name,
      age: (m['age'] as num?)?.toInt() ?? child.age,
      dob: m['dob'] as String? ?? child.dob,
      diagnosis: m['diagnosis'] as String? ?? child.diagnosis,
      school: m['school'] as String? ?? child.school,
      grade: m['grade'] as String? ?? child.grade,
      homeroom: m['homeroom'] as String? ?? child.homeroom,
      therapist: m['therapist'] as String? ?? child.therapist,
      careNotes: m['careNotes'] as String? ?? child.careNotes,
      careTeam: _careTeam,
      knownTriggers: List<String>.from(m['knownTriggers'] as List? ?? child.knownTriggers),
    );
    notifyListeners();
  }

  void toggleEditing() {
    editing = !editing;
    notifyListeners();
  }

  void updateCareNotes(String value) {
    child.careNotes = value;
    notifyListeners();
    _repo?.updateChild({'careNotes': value});
  }

  Future<void> setChildProfile({
    required String name,
    required int age,
    required String dob,
    required String diagnosis,
    required String school,
    required String grade,
    required String homeroom,
    required String therapist,
    required String careNotes,
    required List<String> knownTriggers,
  }) async {
    final updatedChild = ChildProfile(
      name: name,
      age: age,
      dob: dob,
      diagnosis: diagnosis,
      school: school,
      grade: grade,
      homeroom: homeroom,
      therapist: therapist,
      careNotes: careNotes,
      careTeam: child.careTeam,
      knownTriggers: knownTriggers,
    );

    final childFields = {
      'name': name,
      'age': age,
      'dob': dob,
      'diagnosis': diagnosis,
      'school': school,
      'grade': grade,
      'homeroom': homeroom,
      'therapist': therapist,
      'careNotes': careNotes,
      'knownTriggers': knownTriggers,
    };
    final repo = _repo;
    if (repo != null) await repo.updateChild(childFields);

    child = updatedChild;
    notifyListeners();
  }

  Future<void> addCareTeamMember(CareTeamMember member) async {
    await _repo?.addCareTeamMember(member.toMap(), _careTeam.length);
  }

  Future<void> updateCareTeamMember(int index, CareTeamMember member) async {
    final id = child.careTeam[index].id;
    if (id == null) return;
    await _repo?.updateCareTeamMember(id, member.toMap());
  }

  Future<void> removeCareTeamMember(int index) async {
    final id = child.careTeam[index].id;
    if (id == null) return;
    await _repo?.removeCareTeamMember(id);
  }

  void setTriggerEnabled(String trigger, bool enabled) {
    if (enabled) {
      if (!child.knownTriggers.contains(trigger)) child.knownTriggers.add(trigger);
    } else {
      child.knownTriggers.remove(trigger);
    }
    notifyListeners();
    _repo?.updateChild({'knownTriggers': child.knownTriggers});
  }

  void addCustomTrigger(String trigger) {
    final trimmed = trigger.trim();
    if (trimmed.isEmpty || child.knownTriggers.contains(trimmed)) return;
    child.knownTriggers.add(trimmed);
    notifyListeners();
    _repo?.updateChild({'knownTriggers': child.knownTriggers});
  }

  void removeTrigger(String trigger) {
    child.knownTriggers.remove(trigger);
    notifyListeners();
    _repo?.updateChild({'knownTriggers': child.knownTriggers});
  }

  void clearTriggers() {
    if (child.knownTriggers.isEmpty) return;
    child.knownTriggers.clear();
    notifyListeners();
    _repo?.updateChild({'knownTriggers': const <String>[]});
  }

  void detach() {
    _familySub?.cancel();
    _careTeamSub?.cancel();
    _familySub = null;
    _careTeamSub = null;
    _repo = null;
    _childMap = null;
    _careTeam = const [];
    child = _defaultChildProfile();
    editing = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _familySub?.cancel();
    _careTeamSub?.cancel();
    super.dispose();
  }
}

/// Tracks who's currently signed in. Credential checking itself happens
/// in AccountsState (backed by Firebase Auth) — this just reflects the
/// result and, once a familyId is known, wires up the other states
/// (Device/Profile/Notifications/Settings) to that family's Firestore
/// data via linkStates.
class AuthState extends ChangeNotifier {
  bool isLoggedIn = false;
  String name = '';
  String email = '';
  String phone = '';
  String? uid;
  String? familyId;

  DeviceState? _device;
  ProfileState? _profile;
  NotificationsState? _notifications;
  SettingsState? _settings;
  BleState? _ble;

  /// Called once at app start (see main.dart) so loginAs can attach
  /// the other providers as soon as a family is known.
  void linkStates({
    required DeviceState device,
    required ProfileState profile,
    required NotificationsState notifications,
    required SettingsState settings,
    BleState? ble,
  }) {
    _ble = ble;
    _device = device;
    _profile = profile;
    _notifications = notifications;
    _settings = settings;

    // DeviceState writes the child's name into alert notifications, so keep
    // it in step with the real profile rather than a hard-coded placeholder.
    device.childName = profile.child.name;
    profile.addListener(() => device.childName = profile.child.name);
  }

  void loginAs({
    required String name,
    required String email,
    String phone = '',
    String? uid,
    String? familyId,
  }) {
    isLoggedIn = true;
    this.name = name;
    this.email = email;
    this.phone = phone;
    this.uid = uid;
    this.familyId = familyId;
    notifyListeners();

    if (familyId != null) {
      final repo = FamilyRepository(familyId);
      _device?.attach(repo);
      _profile?.attach(repo);
      _notifications?.attach(repo);
      _settings?.attach(repo);
    }

    // Tie the paired watch to this account: load it and reconnect.
    if (uid != null) {
      unawaited(_ble?.attachUser(uid) ?? Future<void>.value());
    }
  }

  void logout() {
    _ble?.detachUser();
    _device?.detach();
    _profile?.detach();
    _notifications?.detach();
    _settings?.detach();
    isLoggedIn = false;
    name = '';
    email = '';
    phone = '';
    uid = null;
    familyId = null;
    notifyListeners();
  }

  /// Refreshes the locally displayed name/phone. The email on a Firebase
  /// Auth account can't be silently swapped like this — see
  /// AccountsState.updateProfile, which goes through FirebaseAuth
  /// properly (and requires re-verification for real email changes).
  void updateAccount({required String name, required String phone}) {
    this.name = name;
    this.phone = phone;
    notifyListeners();
  }
}

/// Thin wrapper around AuthRepository so screens keep using
/// context.read<AccountsState>() like before — the difference is every
/// method now really talks to Firebase Auth + Firestore and returns a
/// Future<AuthOutcome> instead of mutating an in-memory list.
class AccountsState extends ChangeNotifier {
  final AuthRepository _repo = AuthRepository();

  Future<AuthOutcome> signIn({required String email, required String password}) =>
      _repo.signIn(email: email, password: password);

  Future<AuthOutcome> signUp({
    required String name,
    required String email,
    required String password,
    Map<String, dynamic>? childProfile,
    List<String>? knownTriggers,
  }) =>
      _repo.signUp(
        name: name,
        email: email,
        password: password,
        childProfile: childProfile,
        knownTriggers: knownTriggers,
      );

  Future<AuthOutcome> invite({
    required String name,
    required String email,
    required String familyId,
  }) =>
      _repo.invite(name: name, email: email, familyId: familyId);

  Future<AuthOutcome> acceptInvite({
    required String email,
    required String name,
    required String password,
  }) =>
      _repo.acceptInvite(email: email, name: name, password: password);

  Future<AuthOutcome> sendPasswordReset(String email) => _repo.sendPasswordReset(email);

  Future<AuthOutcome> changePassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      _repo.changePassword(currentPassword: currentPassword, newPassword: newPassword);

  Future<AuthOutcome> updateProfile({required String name, required String phone}) =>
      _repo.updateProfile(name: name, phone: phone);

  Future<AuthOutcome> deleteAccount() => _repo.deleteAccount();

  Future<void> signOut() => _repo.signOut();
}

class SettingsState extends ChangeNotifier {
  // Privacy & Data
  bool shareWithCareTeam = true;
  bool shareWithTherapist = true;
  bool locationSharing = false;

  // Notifications
  bool notifyOverwhelmed = true;
  bool notifyElevated = true;
  bool notifyCaregiverNotes = true;
  bool notifyWeeklySummary = true;
  bool notifyBatteryLow = true;
  TimeOfDay quietHoursStart = const TimeOfDay(hour: 21, minute: 0);
  TimeOfDay quietHoursEnd = const TimeOfDay(hour: 7, minute: 0);

  FamilyRepository? _repo;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;

  void attach(FamilyRepository repo) {
    _repo = repo;
    _sub?.cancel();
    _sub = repo.familyStream().listen((snap) {
      final s = snap.data()?['settings'] as Map<String, dynamic>?;
      if (s == null) return;
      shareWithCareTeam = s['shareWithCareTeam'] as bool? ?? shareWithCareTeam;
      shareWithTherapist = s['shareWithTherapist'] as bool? ?? shareWithTherapist;
      locationSharing = s['locationSharing'] as bool? ?? locationSharing;
      notifyOverwhelmed = s['notifyOverwhelmed'] as bool? ?? notifyOverwhelmed;
      notifyElevated = s['notifyElevated'] as bool? ?? notifyElevated;
      notifyCaregiverNotes = s['notifyCaregiverNotes'] as bool? ?? notifyCaregiverNotes;
      notifyWeeklySummary = s['notifyWeeklySummary'] as bool? ?? notifyWeeklySummary;
      notifyBatteryLow = s['notifyBatteryLow'] as bool? ?? notifyBatteryLow;
      final startMin = (s['quietHoursStartMinutes'] as num?)?.toInt();
      final endMin = (s['quietHoursEndMinutes'] as num?)?.toInt();
      if (startMin != null) quietHoursStart = TimeOfDay(hour: startMin ~/ 60, minute: startMin % 60);
      if (endMin != null) quietHoursEnd = TimeOfDay(hour: endMin ~/ 60, minute: endMin % 60);
      notifyListeners();
    });
  }

  void detach() {
    _sub?.cancel();
    _sub = null;
    _repo = null;
    shareWithCareTeam = true;
    shareWithTherapist = true;
    locationSharing = false;
    notifyOverwhelmed = true;
    notifyElevated = true;
    notifyCaregiverNotes = true;
    notifyWeeklySummary = true;
    notifyBatteryLow = true;
    quietHoursStart = const TimeOfDay(hour: 21, minute: 0);
    quietHoursEnd = const TimeOfDay(hour: 7, minute: 0);
    notifyListeners();
  }

  void setPrivacy({bool? careTeam, bool? therapist, bool? location}) {
    if (careTeam != null) shareWithCareTeam = careTeam;
    if (therapist != null) shareWithTherapist = therapist;
    if (location != null) locationSharing = location;
    notifyListeners();
    _repo?.updateSettings({
      if (careTeam != null) 'shareWithCareTeam': careTeam,
      if (therapist != null) 'shareWithTherapist': therapist,
      if (location != null) 'locationSharing': location,
    });
  }

  void setNotification({
    bool? overwhelmed,
    bool? elevated,
    bool? caregiverNotes,
    bool? weeklySummary,
    bool? batteryLow,
  }) {
    if (overwhelmed != null) notifyOverwhelmed = overwhelmed;
    if (elevated != null) notifyElevated = elevated;
    if (caregiverNotes != null) notifyCaregiverNotes = caregiverNotes;
    if (weeklySummary != null) notifyWeeklySummary = weeklySummary;
    if (batteryLow != null) notifyBatteryLow = batteryLow;
    notifyListeners();
    _repo?.updateSettings({
      if (overwhelmed != null) 'notifyOverwhelmed': overwhelmed,
      if (elevated != null) 'notifyElevated': elevated,
      if (caregiverNotes != null) 'notifyCaregiverNotes': caregiverNotes,
      if (weeklySummary != null) 'notifyWeeklySummary': weeklySummary,
      if (batteryLow != null) 'notifyBatteryLow': batteryLow,
    });
  }

  void setQuietHours(TimeOfDay start, TimeOfDay end) {
    quietHoursStart = start;
    quietHoursEnd = end;
    notifyListeners();
    _repo?.updateSettings({
      'quietHoursStartMinutes': start.hour * 60 + start.minute,
      'quietHoursEndMinutes': end.hour * 60 + end.minute,
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
