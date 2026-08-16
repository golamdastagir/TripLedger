import 'package:cloud_firestore/cloud_firestore.dart';

import '../profile/user_profile_service.dart';
import 'invitation_model.dart';

class InvitationService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final UserProfileService _profileService = UserProfileService();

  CollectionReference<Map<String, dynamic>> tripInvitations(String tripId) {
    return _firestore.collection('trips').doc(tripId).collection('invitations');
  }

  Future<String> sendInvite({
    required String tripId,
    required String email,
    required String invitedBy,
    String? memberId,
    String? toUserId,
  }) async {
    final inviteRef = tripInvitations(tripId).doc();
    final invitation = InvitationModel(
      id: inviteRef.id,
      tripId: tripId,
      email: email.toLowerCase().trim(),
      status: InvitationStatus.pending,
      createdAt: DateTime.now(),
      invitedBy: invitedBy,
    );

    await inviteRef.set({
      ...invitation.toMap(),
      if (memberId != null && memberId.isNotEmpty) 'memberId': memberId,
      if (toUserId != null && toUserId.isNotEmpty) 'toUserId': toUserId,
    });
    return inviteRef.id;
  }

  Future<String> inviteExistingMember({
    required String tripId,
    required String memberId,
    required String email,
    required String invitedBy,
    String? name,
    String? userId,
  }) async {
    final normalizedEmail = email.toLowerCase().trim();
    final inviteRef = tripInvitations(tripId).doc();
    final invitation = InvitationModel(
      id: inviteRef.id,
      tripId: tripId,
      email: normalizedEmail,
      status: InvitationStatus.pending,
      createdAt: DateTime.now(),
      invitedBy: invitedBy,
    );
    final memberRef = _firestore
        .collection('trips')
        .doc(tripId)
        .collection('members')
        .doc(memberId);
    final batch = _firestore.batch();

    batch.set(inviteRef, {
      ...invitation.toMap(),
      'memberId': memberId,
      if (userId != null && userId.isNotEmpty) 'toUserId': userId,
    });
    batch.update(memberRef, {
      'email': normalizedEmail,
      if (name != null && name.isNotEmpty) 'name': name,
      if (userId != null && userId.isNotEmpty) 'userId': userId,
      'status': 'pending',
      'isActive': true,
      'pendingInvitationId': inviteRef.id,
    });

    await batch.commit();
    return inviteRef.id;
  }

  Future<List<InvitationModel>> fetchPendingInvitationsByEmail(
    String email,
  ) async {
    final normalizedEmail = email.toLowerCase().trim();
    final query = await _firestore
        .collectionGroup('invitations')
        .where('email', isEqualTo: normalizedEmail)
        .get();

    return query.docs
        .map((doc) => InvitationModel.fromMap(doc.id, doc.data()))
        .where((invite) => invite.status == InvitationStatus.pending)
        .toList();
  }

  Future<List<InvitationModel>> fetchPendingInvitationsForUser({
    required String userId,
    String? email,
  }) async {
    final normalizedEmail = email?.toLowerCase().trim();
    final trips = await _firestore.collection('trips').get();
    final invitations = <InvitationModel>[];

    for (final trip in trips.docs) {
      final snapshot = await trip.reference.collection('invitations').get();
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final status =
            data['status'] as String? ?? InvitationStatus.pending.name;
        if (status != InvitationStatus.pending.name) continue;

        final toUserId = data['toUserId'] as String? ?? '';
        final inviteEmail = (data['email'] as String?)?.toLowerCase().trim();
        final matchesUser = toUserId.isNotEmpty && toUserId == userId;
        final matchesEmail =
            normalizedEmail != null &&
            normalizedEmail.isNotEmpty &&
            inviteEmail == normalizedEmail;

        if (matchesUser || matchesEmail) {
          invitations.add(InvitationModel.fromMap(doc.id, data));
        }
      }
    }

    invitations.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return invitations;
  }

  Future<void> acceptInvitation({
    required String tripId,
    required String inviteId,
    required String userId,
  }) async {
    final inviteRef = tripInvitations(tripId).doc(inviteId);
    await inviteRef.update({'status': InvitationStatus.accepted.name});
    await _linkUserToMemberByEmail(
      tripId: tripId,
      userId: userId,
      inviteId: inviteId,
    );
  }

  Future<void> declineInvitation({
    required String tripId,
    required String inviteId,
  }) async {
    await tripInvitations(
      tripId,
    ).doc(inviteId).update({'status': InvitationStatus.declined.name});
  }

  Future<void> attachEmailToMember({
    required String tripId,
    required String memberId,
    required String email,
  }) async {
    final memberRef = _firestore
        .collection('trips')
        .doc(tripId)
        .collection('members')
        .doc(memberId);
    await memberRef.update({'email': email.toLowerCase().trim()});
  }

  Future<void> linkUserAfterLogin({
    required String userId,
    required String email,
    String? name,
  }) async {
    final normalizedEmail = email.toLowerCase().trim();
    final tripQuery = await _firestore.collection('trips').get();

    for (final tripDoc in tripQuery.docs) {
      final membersRef = tripDoc.reference.collection('members');
      final emailMatch = await membersRef
          .where('email', isEqualTo: normalizedEmail)
          .get();

      if (emailMatch.docs.isNotEmpty) {
        for (final memberDoc in emailMatch.docs) {
          await memberDoc.reference.update({
            'userId': userId,
            'status': 'pending',
            'isActive': true,
          });
        }
        continue;
      }

      if (name != null && name.isNotEmpty) {
        final nameMatch = await membersRef
            .where('name', isEqualTo: name.trim())
            .get();
        if (nameMatch.docs.length == 1) {
          await nameMatch.docs.first.reference.update({
            'userId': userId,
            'email': normalizedEmail,
            'status': 'pending',
            'isActive': true,
          });
        }
      }
    }
  }

  Future<void> _linkUserToMemberByEmail({
    required String tripId,
    required String userId,
    required String inviteId,
  }) async {
    final invite = await tripInvitations(tripId).doc(inviteId).get();
    if (!invite.exists) return;

    final email = (invite.data()?['email'] as String?)?.toLowerCase().trim();
    if (email == null || email.isEmpty) return;

    final memberId = invite.data()?['memberId'] as String?;
    if (memberId != null && memberId.isNotEmpty) {
      final memberRef = _firestore
          .collection('trips')
          .doc(tripId)
          .collection('members')
          .doc(memberId);
      final profile = await _profileService.fetchProfile(userId);
      await memberRef.update({
        'userId': userId,
        if (profile != null && profile.name.isNotEmpty) 'name': profile.name,
        if (profile != null) 'email': profile.email,
        'status': 'active',
        'isActive': true,
        'pendingInvitationId': FieldValue.delete(),
      });
      return;
    }

    final membersQuery = await _firestore
        .collection('trips')
        .doc(tripId)
        .collection('members')
        .where('email', isEqualTo: email)
        .get();

    for (final memberDoc in membersQuery.docs) {
      final profile = await _profileService.fetchProfile(userId);
      await memberDoc.reference.update({
        'userId': userId,
        if (profile != null && profile.name.isNotEmpty) 'name': profile.name,
        if (profile != null) 'email': profile.email,
        'status': 'active',
        'isActive': true,
        'pendingInvitationId': FieldValue.delete(),
      });
    }
  }
}
