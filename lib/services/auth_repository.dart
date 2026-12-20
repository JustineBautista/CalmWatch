import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'family_repository.dart';

/// Outcome of a sign-in/sign-up/accept-invite attempt. Screens branch on
/// this instead of catching FirebaseAuthException themselves, so the
/// "unknown email vs pending invite vs wrong password" messaging the
/// original mock UI had is preserved with a real backend underneath.
class AuthOutcome {
  final bool success;
  final String? error;
  final bool pendingInvite;
  final String? inviteName;
  final String? uid;
  final String? familyId;
  final String? name;
  final String? phone;

  const AuthOutcome({
    this.success = false,
    this.error,
    this.pendingInvite = false,
    this.inviteName,
    this.uid,
    this.familyId,
    this.name,
    this.phone,
  });
}

/// Wraps FirebaseAuth + the `users`/`invites` Firestore collections.
/// Firebase Auth deliberately won't let a client ask "does this email
/// exist?" outright (that would let anyone enumerate accounts), so the
/// old `findByEmail`-first flow is replaced with "try the sign-in, then
/// interpret the error" — the standard, safer pattern.
class AuthRepository {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  User? get currentUser => _auth.currentUser;

  DocumentReference<Map<String, dynamic>> _inviteDoc(String email) =>
      _db.collection('invites').doc(email.trim().toLowerCase());

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  Future<Map<String, dynamic>?> _userData(String uid) async {
    final snap = await _userDoc(uid).get();
    return snap.data();
  }

  /// Step 1 of signing in: try the real credentials first.
  ///
  /// Uses the same [_auth] / [_db] instances, and the same
  /// try/success/FirebaseAuthException/FirebaseException shape, as
  /// [signUp] below — only the Firebase call and the error-code mapping
  /// differ.
  Future<AuthOutcome> signIn({required String email, required String password}) async {
    if (email.trim().isEmpty || !_looksLikeEmail(email)) {
      return const AuthOutcome(error: 'Enter a valid email address.');
    }
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final uid = cred.user!.uid;
      final data = await _userData(uid);
      return AuthOutcome(
        success: true,
        uid: uid,
        familyId: data?['familyId'] as String?,
        name: data?['name'] as String? ?? cred.user!.displayName ?? email.trim(),
        phone: data?['phone'] as String? ?? '',
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        // Could be a genuinely unknown email, or someone invited from a
        // Care Team who hasn't set a password yet — check for a pending
        // invite before showing "no account found".
        final invite = await _inviteDoc(email).get();
        final inviteData = invite.data();
        if (invite.exists && inviteData?['status'] == 'pending') {
          return AuthOutcome(pendingInvite: true, inviteName: inviteData?['name'] as String?);
        }
        return const AuthOutcome(error: 'No account found for that email.');
      }
      if (e.code == 'wrong-password') {
        return const AuthOutcome(error: 'Incorrect password. Please try again.');
      }
      if (e.code == 'invalid-credential') {
        // Modern Firebase projects return this single code for both a
        // wrong password AND an unknown email, to prevent account
        // enumeration — so still check for a pending invite (that path
        // is common enough to be worth the extra read) before falling
        // back to a message that covers both possibilities honestly.
        final invite = await _inviteDoc(email).get();
        final inviteData = invite.data();
        if (invite.exists && inviteData?['status'] == 'pending') {
          return AuthOutcome(pendingInvite: true, inviteName: inviteData?['name'] as String?);
        }
        return const AuthOutcome(error: 'Incorrect email or password.');
      }
      if (e.code == 'invalid-email') {
        return const AuthOutcome(error: 'That email address looks invalid.');
      }
      if (e.code == 'user-disabled') {
        return const AuthOutcome(error: 'This account has been disabled. Contact support.');
      }
      if (e.code == 'too-many-requests') {
        return const AuthOutcome(
          error: 'Too many attempts. Please wait a moment and try again.',
        );
      }
      if (e.code == 'network-request-failed') {
        return const AuthOutcome(
          error: 'No internet connection. Check your network and try again.',
        );
      }
      return AuthOutcome(error: e.message ?? 'Sign-in failed. Please try again.');
    } on FirebaseException catch (e) {
      return AuthOutcome(
        error: e.message ?? 'Could not load your account data. Please try again.',
      );
    }
  }

  bool _looksLikeEmail(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());

  /// Creates a brand-new Guardian + a brand-new family, seeded with the
  /// same starter profile the old mock data used so the app doesn't open
  /// to an empty shell on first run.
  Future<AuthOutcome> signUp({
    required String name,
    required String email,
    required String password,
    Map<String, dynamic>? childProfile,
    List<String>? knownTriggers,
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final uid = cred.user!.uid;
      await cred.user!.updateDisplayName(name);

      final childSeed = <String, dynamic>{..._defaultChildSeed()};
      if (childProfile != null) {
        childSeed.addAll(childProfile);
      }
      if (knownTriggers != null) childSeed['knownTriggers'] = knownTriggers;

      final familyId = await FamilyRepository.createFamily(
        ownerUid: uid,
        child: childSeed,
        settings: _defaultSettingsSeed(),
      );

      // Family subcollection rules resolve the caller's family through
      // users/{uid}, so establish that membership before seeding any data.
      await _userDoc(uid).set({
        'name': name,
        'email': email.trim(),
        'phone': '',
        'familyId': familyId,
        'role': 'guardian',
        'createdAt': FieldValue.serverTimestamp(),
      });

      await FamilyRepository.seedWelcomeNotification(familyId, _defaultChildSeed()['name'] as String);

      // Make this Guardian the primary Care Team entry.
      await _db
          .collection('families')
          .doc(familyId)
          .collection('careTeam')
          .add({
        'name': name,
        'role': 'Guardian (Primary)',
        'phone': '',
        'email': email.trim(),
        'colorValue': 0xFF6366F1,
        'guardianStatus': 'active',
        'order': 0,
      });

      return AuthOutcome(success: true, uid: uid, familyId: familyId);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        return const AuthOutcome(error: 'An account with that email already exists.');
      }
      if (e.code == 'weak-password') {
        return const AuthOutcome(error: 'Use at least 6 characters.');
      }
      if (e.code == 'invalid-email') {
        return const AuthOutcome(error: 'That email address looks invalid.');
      }
      if (e.code == 'network-request-failed') {
        return const AuthOutcome(
          error: 'No internet connection. Check your network and try again.',
        );
      }
      return AuthOutcome(error: e.message ?? 'Could not create your account.');
    } on FirebaseException catch (e) {
      return AuthOutcome(
        error: 'Your account may have been created, but its data could not be saved: '
            '${e.message ?? 'Firestore request failed.'} Sign in again or check Firestore rules.',
      );
    }
  }

  /// Creates an invite record so someone can be added to the Care Team
  /// as a Guardian without an Admin SDK (which a Flutter client can't
  /// call). The account itself is created when they actually accept.
  Future<AuthOutcome> invite({
    required String name,
    required String email,
    required String familyId,
  }) async {
    final normalized = email.trim().toLowerCase();
    final existing = await _inviteDoc(normalized).get();
    if (existing.exists) {
      return const AuthOutcome(error: 'That email already has a pending or active invite.');
    }
    await _inviteDoc(normalized).set({
      'name': name,
      'email': email.trim(),
      'familyId': familyId,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
    return const AuthOutcome(success: true);
  }

  /// Finishes an invite: creates the real Firebase Auth account for the
  /// invited person and attaches them to the inviting family.
  Future<AuthOutcome> acceptInvite({
    required String email,
    required String name,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    final inviteSnap = await _inviteDoc(normalized).get();
    final invite = inviteSnap.data();
    if (invite == null || invite['status'] != 'pending') {
      return const AuthOutcome(error: 'This invite is no longer valid.');
    }
    final familyId = invite['familyId'] as String;

    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final uid = cred.user!.uid;
      await cred.user!.updateDisplayName(name);

      await _userDoc(uid).set({
        'name': name,
        'email': email.trim(),
        'phone': '',
        'familyId': familyId,
        'role': 'guardian',
        'createdAt': FieldValue.serverTimestamp(),
      });
      await _inviteDoc(normalized).update({'status': 'accepted'});

      // Flip this person's Care Team entry from "Invite pending" to
      // "Guardian access" now that they've actually claimed the invite.
      final careTeamMatch = await _db
          .collection('families')
          .doc(familyId)
          .collection('careTeam')
          .where('email', isEqualTo: email.trim())
          .limit(1)
          .get();
      if (careTeamMatch.docs.isNotEmpty) {
        await careTeamMatch.docs.first.reference.update({'guardianStatus': 'active'});
      }

      return AuthOutcome(success: true, uid: uid, familyId: familyId);
    } on FirebaseAuthException catch (e) {
      return AuthOutcome(error: e.message ?? 'Could not finish accepting the invite.');
    }
  }

  Future<AuthOutcome> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
      return const AuthOutcome(success: true);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        return const AuthOutcome(error: 'No account found for that email.');
      }
      return AuthOutcome(error: e.message ?? 'Could not send the reset email.');
    }
  }

  Future<AuthOutcome> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      return const AuthOutcome(error: 'You need to sign in again first.');
    }
    try {
      final cred = EmailAuthProvider.credential(email: user.email!, password: currentPassword);
      await user.reauthenticateWithCredential(cred);
      await user.updatePassword(newPassword);
      return const AuthOutcome(success: true);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password') {
        return const AuthOutcome(error: 'Current password is incorrect.');
      }
      return AuthOutcome(error: e.message ?? 'Could not update your password.');
    }
  }

  Future<AuthOutcome> updateProfile({required String name, required String phone}) async {
    final user = _auth.currentUser;
    if (user == null) return const AuthOutcome(error: 'Not signed in.');
    await user.updateDisplayName(name);
    await _userDoc(user.uid).set({'name': name, 'phone': phone}, SetOptions(merge: true));
    return const AuthOutcome(success: true);
  }

  /// Deletes the signed-in Guardian's own account. Firebase requires a
  /// recent sign-in for this — surface that as a clear message instead
  /// of a raw exception if it happens.
  Future<AuthOutcome> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return const AuthOutcome(error: 'Not signed in.');
    try {
      await _userDoc(user.uid).delete();
      await user.delete();
      return const AuthOutcome(success: true);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        return const AuthOutcome(
          error: 'For your security, please sign out and sign in again before deleting your account.',
        );
      }
      return AuthOutcome(error: e.message ?? 'Could not delete your account.');
    }
  }

  Future<void> signOut() => _auth.signOut();

  Map<String, dynamic> _defaultChildSeed() => {
        'name': 'Emma Chen',
        'age': 8,
        'dob': 'Mar 14, 2016',
        'diagnosis': 'Autism Spectrum Disorder · Level 2',
        'school': 'Lincoln Elementary',
        'grade': '3rd Grade',
        'homeroom': 'Ms. Ana Johnson',
        'therapist': 'Dr. Kenji Park',
        'careNotes': 'Sensitive to transitions and crowded spaces. Responds well to '
            'pressure vests and quiet time.',
        'knownTriggers': ['Unexpected transitions', 'Crowded spaces'],
      };

  Map<String, dynamic> _defaultSettingsSeed() => {
        'shareWithCareTeam': true,
        'shareWithTherapist': true,
        'locationSharing': false,
        'notifyOverwhelmed': true,
        'notifyElevated': true,
        'notifyCaregiverNotes': true,
        'notifyWeeklySummary': true,
        'notifyBatteryLow': true,
        'quietHoursStartMinutes': 21 * 60,
        'quietHoursEndMinutes': 7 * 60,
      };
}
