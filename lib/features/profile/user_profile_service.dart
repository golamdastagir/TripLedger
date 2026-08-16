import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'user_profile_model.dart';

class UserProfileService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  DocumentReference<Map<String, dynamic>> userRef(String userId) {
    return _users.doc(userId);
  }

  Stream<UserProfileModel?> watchProfile(String userId) {
    return userRef(userId).snapshots().map((snapshot) {
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return null;
      return UserProfileModel.fromMap(snapshot.id, data);
    });
  }

  Future<UserProfileModel?> fetchProfile(String userId) async {
    final snapshot = await userRef(userId).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return UserProfileModel.fromMap(snapshot.id, data);
  }

  Future<UserProfileModel?> findByEmail(String email) async {
    final normalizedEmail = email.toLowerCase().trim();
    final snapshot = await _users
        .where('emailLower', isEqualTo: normalizedEmail)
        .limit(1)
        .get();

    if (snapshot.docs.isEmpty) return null;
    final doc = snapshot.docs.first;
    return UserProfileModel.fromMap(doc.id, doc.data());
  }

  Future<int> fetchFriendCount(String userId) async {
    final snapshot = await userRef(userId).collection('friends').get();
    return snapshot.docs.length;
  }

  Future<void> ensureProfileForUser(User user) async {
    final email = user.email?.toLowerCase().trim();
    if (email == null || email.isEmpty) return;

    final ref = userRef(user.uid);
    final snapshot = await ref.get();
    final now = DateTime.now();

    if (snapshot.exists) {
      await ref.set({
        'name': user.displayName ?? snapshot.data()?['name'] ?? '',
        'uid': user.uid,
        'email': email,
        'emailLower': email,
        'profilePictureUrl':
            user.photoURL ?? snapshot.data()?['profilePictureUrl'] ?? '',
        'photoUrl': user.photoURL ?? snapshot.data()?['photoUrl'] ?? '',
        'updatedAt': Timestamp.fromDate(now),
        'lastActiveAt': Timestamp.fromDate(now),
      }, SetOptions(merge: true));
      return;
    }

    await ref.set(
      UserProfileModel(
        id: user.uid,
        name: user.displayName ?? '',
        email: email,
        profilePictureUrl: user.photoURL ?? '',
        dateOfBirth: '',
        gender: '',
        bio: '',
        createdAt: now,
        updatedAt: now,
        lastActiveAt: now,
      ).toMap(),
    );
  }

  Future<void> createRegisteredProfile({
    required String uid,
    required String name,
    required String email,
    required String dateOfBirth,
    required String gender,
    String photoUrl = '',
    String bio = '',
  }) async {
    final now = DateTime.now();
    await userRef(uid).set(
      UserProfileModel(
        id: uid,
        name: name,
        email: email.toLowerCase().trim(),
        profilePictureUrl: photoUrl,
        dateOfBirth: dateOfBirth,
        gender: gender,
        bio: bio,
        createdAt: now,
        updatedAt: now,
        lastActiveAt: now,
      ).toMap(),
      SetOptions(merge: true),
    );
  }

  Future<void> updateProfile(UserProfileModel profile) async {
    await userRef(profile.id).set(profile.toMap(), SetOptions(merge: true));
  }
}
