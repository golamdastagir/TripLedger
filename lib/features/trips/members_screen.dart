import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/member_model.dart';
import '../../core/utils/confirm_delete.dart';
import '../../state/providers/auth_provider.dart';
import '../../state/providers/trip_provider.dart';
import '../friends/friend_service.dart';
import '../invitations/invitation_service.dart';
import '../profile/user_profile_service.dart';

class MembersScreen extends ConsumerStatefulWidget {
  final String tripId;

  const MembersScreen({super.key, required this.tripId});

  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends ConsumerState<MembersScreen> {
  final _memberController = TextEditingController();
  final _invitationService = InvitationService();
  final _friendService = FriendService();
  final _profileService = UserProfileService();

  bool _isEmail(String value) => value.contains('@') && value.contains('.');

  Future<void> _showMessage(String message) async {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addMember() async {
    final rawText = _memberController.text.trim();
    if (rawText.isEmpty) return;

    final currentUser = ref.read(authServiceProvider).currentUser;
    if (currentUser == null) {
      await _showMessage('Sign in first to add members.');
      return;
    }

    final repo = ref.read(tripRepositoryProvider);
    final now = DateTime.now();

    if (_isEmail(rawText)) {
      final profile = await _friendService.findUserByEmail(rawText);
      if (profile == null) {
        await _showMessage('User not found.');
        return;
      }

      await repo.addTripMember(
        widget.tripId,
        MemberModel(
          id: '',
          tripId: widget.tripId,
          name: profile.name.isEmpty ? profile.email : profile.name,
          email: profile.email,
          userId: profile.id,
          role: MemberRole.viewer,
          contributed: 0,
          isActive: true,
          status: TripMemberStatus.pending,
          createdAt: now,
        ),
      );

      await _invitationService.sendInvite(
        tripId: widget.tripId,
        email: profile.email,
        invitedBy: currentUser.displayName ?? currentUser.email ?? 'Trip owner',
        toUserId: profile.id,
      );

      _memberController.clear();
      await _showMessage('Invitation sent to ${profile.email}.');
      return;
    }

    final friends = await _friendService.fetchFriends(currentUser.uid);
    final lowerInput = rawText.toLowerCase();
    final matchedFriends = friends.where(
      (friend) => friend.name.toLowerCase() == lowerInput,
    );
    final matchedFriend = matchedFriends.isEmpty ? null : matchedFriends.first;

    await repo.addTripMember(
      widget.tripId,
      MemberModel(
        id: '',
        tripId: widget.tripId,
        name: matchedFriend?.name ?? rawText,
        email: matchedFriend?.email,
        userId: matchedFriend?.friendUserId,
        role: MemberRole.viewer,
        contributed: 0,
        isActive: true,
        status: matchedFriend == null
            ? TripMemberStatus.active
            : TripMemberStatus.pending,
        createdAt: now,
      ),
    );

    if (matchedFriend != null) {
      await _invitationService.sendInvite(
        tripId: widget.tripId,
        email: matchedFriend.email,
        invitedBy: currentUser.displayName ?? currentUser.email ?? 'Trip owner',
        toUserId: matchedFriend.friendUserId,
      );
    }

    _memberController.clear();
    await _showMessage(
      matchedFriend == null ? 'Member added.' : 'Invitation sent.',
    );
  }

  Future<void> _updateMemberEmail(MemberModel member) async {
    if (member.isLinked) {
      await _showMessage('Linked member emails cannot be edited.');
      return;
    }

    final controller = TextEditingController(text: member.email ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Update member email'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    if (!mounted) return;

    if (result == null || result.isEmpty) return;
    if (!_isEmail(result)) {
      await _showMessage('Enter a valid email address.');
      return;
    }

    final normalizedEmail = result.toLowerCase().trim();
    final profile = await _friendService.findUserByEmail(normalizedEmail);

    await _invitationService.inviteExistingMember(
      tripId: widget.tripId,
      memberId: member.id,
      email: normalizedEmail,
      invitedBy:
          ref.read(authServiceProvider).currentUser?.displayName ??
          ref.read(authServiceProvider).currentUser?.email ??
          'Trip owner',
      name: profile?.name,
      userId: profile?.id,
    );

    await _showMessage('Invitation sent to $normalizedEmail.');
  }

  Future<void> _updateMemberName(MemberModel member) async {
    if (member.isLinked) {
      await _showMessage('Linked member names come from their profile.');
      return;
    }

    final controller = TextEditingController(text: member.name);
    final result = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Update member name'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(labelText: 'Name'),
            autofocus: true,
            textCapitalization: TextCapitalization.words,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    if (!mounted || result == null) return;

    final name = result.trim();
    if (name.isEmpty) {
      await _showMessage('Enter a member name.');
      return;
    }
    if (name == member.name) return;

    final tripRef = FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.tripId);
    final contributionSnapshot = await tripRef
        .collection('ledger')
        .where('type', isEqualTo: 'contribution')
        .where('memberId', isEqualTo: member.id)
        .get();
    final batch = FirebaseFirestore.instance.batch();

    batch.update(tripRef.collection('members').doc(member.id), {'name': name});
    for (final doc in contributionSnapshot.docs) {
      batch.update(doc.reference, {'memberName': name});
    }

    await batch.commit();
    await _showMessage('Member name updated.');
  }

  Future<void> _bindMemberToFriend(MemberModel member) async {
    final currentUser = ref.read(authServiceProvider).currentUser;
    if (currentUser == null) return;

    final friends = await _friendService.fetchFriends(currentUser.uid);
    if (!mounted) return;

    if (friends.isEmpty) {
      await _showMessage('No friends available to bind.');
      return;
    }

    final selectedFriendId = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Bind to friend'),
        children: friends
            .map(
              (friend) => SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(friend.friendUserId),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(friend.name.isEmpty ? friend.email : friend.name),
                  subtitle: Text(friend.email),
                ),
              ),
            )
            .toList(),
      ),
    );

    if (selectedFriendId == null || !mounted) return;
    final friend = friends.firstWhere(
      (item) => item.friendUserId == selectedFriendId,
    );

    await _invitationService.inviteExistingMember(
      tripId: widget.tripId,
      memberId: member.id,
      email: friend.email,
      invitedBy: currentUser.displayName ?? currentUser.email ?? 'Trip owner',
      name: friend.name.isEmpty ? friend.email : friend.name,
      userId: friend.friendUserId,
    );
    await _showMessage('Invitation sent to ${friend.name}.');
  }

  Future<void> _deleteMember(MemberModel member) async {
    final shouldDelete = await confirmDelete(context);
    if (!shouldDelete) return;

    await ref
        .read(tripRepositoryProvider)
        .deleteTripMember(widget.tripId, member.id);
    await _showMessage('Member deleted from trip.');
  }

  Future<void> _setMemberStatus(
    MemberModel member,
    TripMemberStatus status,
  ) async {
    await ref.read(tripRepositoryProvider).updateTripMember(
      widget.tripId,
      member.id,
      {'isActive': status != TripMemberStatus.inactive, 'status': status.name},
    );
    await _showMessage('Member marked ${status.name}.');
  }

  Future<void> _setMemberRole(MemberModel member, MemberRole role) async {
    final userId = member.userId;
    if (userId == null || userId.isEmpty) {
      await _showMessage('Only registered members can become editors.');
      return;
    }

    final tripRef = FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.tripId);
    final batch = FirebaseFirestore.instance.batch();

    batch.update(tripRef.collection('members').doc(member.id), {
      'role': role.name,
    });
    batch.update(tripRef, {
      'adminIds': role == MemberRole.admin
          ? FieldValue.arrayUnion([userId])
          : FieldValue.arrayRemove([userId]),
    });

    await batch.commit();
    await _showMessage(
      role == MemberRole.admin
          ? '${member.name} is now an editor.'
          : '${member.name} is now a viewer.',
    );
  }

  Future<void> _refreshMembers() async {
    await FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.tripId)
        .collection('members')
        .get();
    await FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.tripId)
        .get();
  }

  String _roleLabel(MemberModel member) {
    if (member.role == MemberRole.owner || member.role == MemberRole.admin) {
      return 'EDITOR';
    }
    return 'VIEWER';
  }

  Color _statusColor(BuildContext context, TripMemberStatus status) {
    return switch (status) {
      TripMemberStatus.active => Colors.green,
      TripMemberStatus.pending => Colors.orange,
      TripMemberStatus.inactive => Theme.of(context).colorScheme.outline,
      TripMemberStatus.removed => Theme.of(context).colorScheme.error,
    };
  }

  Widget _memberAvatar(MemberModel member) {
    final fallback = CircleAvatar(
      child: Text(member.name.isNotEmpty ? member.name[0].toUpperCase() : '?'),
    );

    final userId = member.userId;
    if (userId == null || userId.isEmpty) return fallback;

    return FutureBuilder(
      future: _profileService.fetchProfile(userId),
      builder: (context, snapshot) {
        final url = snapshot.data?.profilePictureUrl ?? '';
        if (url.isEmpty) return fallback;
        return CircleAvatar(backgroundImage: NetworkImage(url));
      },
    );
  }

  @override
  void dispose() {
    _memberController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tripStream = FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.tripId)
        .snapshots();
    final membersStream = FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.tripId)
        .collection('members')
        .snapshots();

    return Scaffold(
      appBar: AppBar(title: const Text('Members')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: tripStream,
        builder: (context, tripSnapshot) {
          final tripData = tripSnapshot.data?.data() ?? {};
          final ownerId = tripData['ownerId'] as String? ?? '';
          final adminIds =
              (tripData['adminIds'] as List<dynamic>?)?.cast<String>() ??
              const <String>[];
          final currentUserId = ref.watch(authStateProvider).asData?.value?.uid;
          final canManageRoles =
              currentUserId != null &&
              (currentUserId == ownerId || adminIds.contains(currentUserId));
          final canManageMembers = canManageRoles;

          return RefreshIndicator(
            onRefresh: _refreshMembers,
            child: ListView(
              padding: const EdgeInsets.all(16),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Text(
                  canManageMembers
                      ? 'Invite and manage trip members'
                      : 'View trip members',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                if (!canManageMembers) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Viewer access: only editors can add, invite, or edit members.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (canManageMembers) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: _memberController,
                    decoration: InputDecoration(
                      labelText: 'Add member by email or name',
                      prefixIcon: const Icon(Icons.person_add),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: _addMember,
                      ),
                    ),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addMember(),
                  ),
                ],
                const SizedBox(height: 24),
                const Text(
                  'Trip Members',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: membersStream,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final docs = snapshot.data?.docs ?? [];
                    final members =
                        docs
                            .map(
                              (doc) => MemberModel.fromMap(doc.id, doc.data()),
                            )
                            .where(
                              (member) =>
                                  member.status != TripMemberStatus.removed,
                            )
                            .toList()
                          ..sort(
                            (a, b) => a.name.toLowerCase().compareTo(
                              b.name.toLowerCase(),
                            ),
                          );

                    if (members.isEmpty) {
                      return const Center(child: Text('No members added yet.'));
                    }

                    return ListView.separated(
                      physics: const NeverScrollableScrollPhysics(),
                      shrinkWrap: true,
                      itemCount: members.length,
                      separatorBuilder: (context, index) => const Divider(),
                      itemBuilder: (context, index) {
                        final member = members[index];
                        final subtitleParts = [
                          if (member.showViewerTag) _roleLabel(member),
                          if (member.email != null) member.email!,
                        ];

                        return ListTile(
                          leading: _memberAvatar(member),
                          title: Text(member.name),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (subtitleParts.isNotEmpty)
                                Text(subtitleParts.join(' - ')),
                              const SizedBox(height: 4),
                              Text(
                                member.status.name.toUpperCase(),
                                style: TextStyle(
                                  color: _statusColor(context, member.status),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          trailing: canManageMembers
                              ? PopupMenuButton<String>(
                                  onSelected: (value) async {
                                    if (value == 'name') {
                                      await _updateMemberName(member);
                                    } else if (value == 'email') {
                                      await _updateMemberEmail(member);
                                    } else if (value == 'bindFriend') {
                                      await _bindMemberToFriend(member);
                                    } else if (value == 'active') {
                                      await _setMemberStatus(
                                        member,
                                        TripMemberStatus.active,
                                      );
                                    } else if (value == 'inactive') {
                                      await _setMemberStatus(
                                        member,
                                        TripMemberStatus.inactive,
                                      );
                                    } else if (value == 'delete') {
                                      await _deleteMember(member);
                                    } else if (value == 'editor') {
                                      await _setMemberRole(
                                        member,
                                        MemberRole.admin,
                                      );
                                    } else if (value == 'viewer') {
                                      await _setMemberRole(
                                        member,
                                        MemberRole.viewer,
                                      );
                                    }
                                  },
                                  itemBuilder: (context) {
                                    return [
                                      if (!member.isLinked)
                                        const PopupMenuItem(
                                          value: 'name',
                                          child: Text('Edit name'),
                                        ),
                                      if (!member.isLinked)
                                        const PopupMenuItem(
                                          value: 'email',
                                          child: Text('Edit email'),
                                        ),
                                      if (!member.isLinked)
                                        const PopupMenuItem(
                                          value: 'bindFriend',
                                          child: Text('Bind friend'),
                                        ),
                                      if (canManageRoles &&
                                          member.isLinked &&
                                          member.role != MemberRole.owner &&
                                          member.role != MemberRole.admin)
                                        const PopupMenuItem(
                                          value: 'editor',
                                          child: Text('Make editor'),
                                        ),
                                      if (canManageRoles &&
                                          member.role == MemberRole.admin)
                                        const PopupMenuItem(
                                          value: 'viewer',
                                          child: Text('Make viewer'),
                                        ),
                                      if (member.status ==
                                          TripMemberStatus.inactive)
                                        const PopupMenuItem(
                                          value: 'active',
                                          child: Text('Mark active'),
                                        )
                                      else
                                        const PopupMenuItem(
                                          value: 'inactive',
                                          child: Text('Mark inactive'),
                                        ),
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Delete from trip'),
                                      ),
                                    ];
                                  },
                                )
                              : null,
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
