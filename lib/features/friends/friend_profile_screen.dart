import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers/auth_provider.dart';
import '../profile/user_profile_model.dart';
import '../profile/user_profile_service.dart';
import 'friend_service.dart';

class FriendProfileScreen extends ConsumerStatefulWidget {
  final String userId;

  const FriendProfileScreen({super.key, required this.userId});

  @override
  ConsumerState<FriendProfileScreen> createState() =>
      _FriendProfileScreenState();
}

class _FriendProfileScreenState extends ConsumerState<FriendProfileScreen> {
  final _profileService = UserProfileService();
  final _friendService = FriendService();

  Future<_FriendProfileData>? _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_FriendProfileData> _load() async {
    final currentUser = ref.read(authServiceProvider).currentUser;
    final profile = await _profileService.fetchProfile(widget.userId);
    final isSelf = currentUser?.uid == widget.userId;
    final isFriend = currentUser == null || isSelf
        ? false
        : await _friendService.areFriends(currentUser.uid, widget.userId);
    final hasPendingOutgoing = currentUser == null || isSelf || isFriend
        ? false
        : await _friendService.hasPendingRequest(
            fromUserId: currentUser.uid,
            toUserId: widget.userId,
          );

    return _FriendProfileData(
      profile: profile,
      isSelf: isSelf,
      isFriend: isFriend,
      hasPendingOutgoing: hasPendingOutgoing,
    );
  }

  Future<void> _sendRequest() async {
    final currentUser = ref.read(authServiceProvider).currentUser;
    if (currentUser == null) return;

    await _friendService.sendFriendRequest(
      fromUserId: currentUser.uid,
      toUserId: widget.userId,
    );
    if (!mounted) return;
    setState(() {
      _future = _load();
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Friend request sent.')));
  }

  Future<void> _refresh() async {
    setState(() {
      _future = _load();
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Friend Profile')),
      body: FutureBuilder<_FriendProfileData>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data;
          final profile = data?.profile;
          if (profile == null) {
            return const Center(child: Text('Profile not found.'));
          }

          final photoUrl = profile.profilePictureUrl;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 44,
                          backgroundImage: photoUrl.isNotEmpty
                              ? NetworkImage(photoUrl)
                              : null,
                          child: photoUrl.isEmpty
                              ? Text(
                                  profile.name.isNotEmpty
                                      ? profile.name[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(fontSize: 28),
                                )
                              : null,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          profile.name.isEmpty ? profile.email : profile.name,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(profile.email),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _InfoTile(label: 'Date of birth', value: profile.dateOfBirth),
                _InfoTile(label: 'Gender', value: profile.gender),
                _InfoTile(label: 'Bio / notes', value: profile.bio),
                const SizedBox(height: 16),
                if (data?.isSelf == true)
                  const OutlinedButton(
                    onPressed: null,
                    child: Text('This is your profile'),
                  )
                else if (data?.isFriend == true)
                  ElevatedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.check),
                    label: const Text('Friends'),
                  )
                else if (data?.hasPendingOutgoing == true)
                  OutlinedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.schedule),
                    label: const Text('Request sent'),
                  )
                else
                  ElevatedButton.icon(
                    onPressed: _sendRequest,
                    icon: const Icon(Icons.person_add),
                    label: const Text('Add friend'),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final String label;
  final String value;

  const _InfoTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(label),
        subtitle: Text(value.isEmpty ? 'Not set' : value),
      ),
    );
  }
}

class _FriendProfileData {
  final UserProfileModel? profile;
  final bool isSelf;
  final bool isFriend;
  final bool hasPendingOutgoing;

  const _FriendProfileData({
    required this.profile,
    required this.isSelf,
    required this.isFriend,
    required this.hasPendingOutgoing,
  });
}
