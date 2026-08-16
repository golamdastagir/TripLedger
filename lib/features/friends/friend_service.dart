import 'package:cloud_firestore/cloud_firestore.dart';

import '../profile/user_profile_model.dart';
import '../profile/user_profile_service.dart';
import 'friend_model.dart';

class FriendService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final UserProfileService _profileService = UserProfileService();

  CollectionReference<Map<String, dynamic>> friendsCollection(String userId) {
    return _firestore.collection('users').doc(userId).collection('friends');
  }

  CollectionReference<Map<String, dynamic>> get _requests =>
      _firestore.collection('friendRequests');

  Stream<List<FriendModel>> watchFriends(String userId) {
    return friendsCollection(userId)
        .orderBy('name')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => FriendModel.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  Future<List<FriendModel>> fetchFriends(String userId) async {
    final snapshot = await friendsCollection(userId).get();
    return snapshot.docs
        .map((doc) => FriendModel.fromMap(doc.id, doc.data()))
        .toList();
  }

  Future<UserProfileModel?> findUserByEmail(String email) {
    return _profileService.findByEmail(email);
  }

  Stream<List<FriendRequestModel>> watchIncomingRequests(String userId) {
    return _requests
        .where('toUserId', isEqualTo: userId)
        .where('status', isEqualTo: FriendRequestStatus.pending.name)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => FriendRequestModel.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  Future<List<FriendRequestModel>> fetchIncomingRequests(String userId) async {
    final snapshot = await _requests
        .where('toUserId', isEqualTo: userId)
        .where('status', isEqualTo: FriendRequestStatus.pending.name)
        .get();

    final requests = snapshot.docs
        .map((doc) => FriendRequestModel.fromMap(doc.id, doc.data()))
        .toList();
    requests.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return requests;
  }

  Future<bool> areFriends(String userId, String otherUserId) async {
    final snapshot = await friendsCollection(userId).doc(otherUserId).get();
    return snapshot.exists;
  }

  Future<bool> hasPendingRequest({
    required String fromUserId,
    required String toUserId,
  }) async {
    final snapshot = await _requests
        .where('fromUserId', isEqualTo: fromUserId)
        .where('toUserId', isEqualTo: toUserId)
        .where('status', isEqualTo: FriendRequestStatus.pending.name)
        .limit(1)
        .get();
    return snapshot.docs.isNotEmpty;
  }

  Future<void> sendFriendRequest({
    required String fromUserId,
    required String toUserId,
  }) async {
    if (fromUserId == toUserId) {
      throw StateError('You cannot send a friend request to yourself.');
    }

    final existingFriend = await friendsCollection(
      fromUserId,
    ).doc(toUserId).get();
    if (existingFriend.exists) {
      throw StateError('This user is already your friend.');
    }

    final existingRequest = await _requests
        .where('fromUserId', whereIn: [fromUserId, toUserId])
        .where('toUserId', whereIn: [fromUserId, toUserId])
        .where('status', isEqualTo: FriendRequestStatus.pending.name)
        .limit(1)
        .get();

    if (existingRequest.docs.isNotEmpty) {
      throw StateError('A pending request already exists.');
    }

    final sender = await _profileService.fetchProfile(fromUserId);
    final ref = _requests.doc();
    await ref.set(
      FriendRequestModel(
        id: ref.id,
        fromUserId: fromUserId,
        toUserId: toUserId,
        status: FriendRequestStatus.pending,
        createdAt: DateTime.now(),
        fromName: sender?.name.trim() ?? '',
        fromEmail: sender?.email.trim() ?? '',
      ).toMap(),
    );
  }

  Future<void> acceptRequest(FriendRequestModel request) async {
    final fromProfile = await _profileService.fetchProfile(request.fromUserId);
    final toProfile = await _profileService.fetchProfile(request.toUserId);
    if (fromProfile == null || toProfile == null) {
      throw StateError('Could not load both user profiles.');
    }

    final batch = _firestore.batch();
    final now = DateTime.now();

    batch.update(_requests.doc(request.id), {
      'status': FriendRequestStatus.accepted.name,
    });
    batch.set(
      friendsCollection(request.fromUserId).doc(request.toUserId),
      _friendRelation(
        userId: request.fromUserId,
        friend: toProfile,
        createdAt: now,
      ),
    );
    batch.set(
      friendsCollection(request.toUserId).doc(request.fromUserId),
      _friendRelation(
        userId: request.toUserId,
        friend: fromProfile,
        createdAt: now,
      ),
    );

    await batch.commit();
  }

  Future<void> declineRequest(String requestId) async {
    await _requests.doc(requestId).update({
      'status': FriendRequestStatus.declined.name,
    });
  }

  Map<String, dynamic> _friendRelation({
    required String userId,
    required UserProfileModel friend,
    required DateTime createdAt,
  }) {
    return FriendModel(
      id: friend.id,
      userId: userId,
      friendUserId: friend.id,
      name: friend.name,
      email: friend.email,
      profilePictureUrl: friend.profilePictureUrl,
      createdAt: createdAt,
    ).toMap();
  }
}
