import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers/auth_provider.dart';
import '../profile/user_profile_model.dart';
import 'friend_profile_screen.dart';
import 'friend_model.dart';
import 'friend_service.dart';

class FriendsScreen extends ConsumerStatefulWidget {
  final bool showAppBar;

  const FriendsScreen({super.key, this.showAppBar = true});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  final _emailController = TextEditingController();
  final _service = FriendService();

  UserProfileModel? _searchResult;
  String? _searchMessage;
  bool _isSearching = false;
  bool _isSending = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  bool _isEmail(String value) => value.contains('@') && value.contains('.');

  Future<void> _search() async {
    final email = _emailController.text.trim();
    if (!_isEmail(email)) {
      setState(() {
        _searchResult = null;
        _searchMessage = 'Enter a valid email address.';
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _searchResult = null;
      _searchMessage = null;
    });

    final result = await _service.findUserByEmail(email);
    if (!mounted) return;

    setState(() {
      _isSearching = false;
      _searchResult = result;
      _searchMessage = result == null ? 'User not found.' : null;
    });
  }

  Future<void> _sendRequest(String fromUserId, String toUserId) async {
    setState(() {
      _isSending = true;
    });

    try {
      await _service.sendFriendRequest(
        fromUserId: fromUserId,
        toUserId: toUserId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Friend request sent.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  Future<void> _refresh(String userId) async {
    await Future.wait([
      _service.fetchFriends(userId),
      _service.fetchIncomingRequests(userId),
    ]);
    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).asData?.value;
    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Friends')),
        body: const Center(child: Text('Please sign in to manage friends.')),
      );
    }

    return Scaffold(
      appBar: widget.showAppBar ? AppBar(title: const Text('Friends')) : null,
      body: RefreshIndicator(
        onRefresh: () => _refresh(user.uid),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: 'Search users by email',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: _isSearching ? null : _search,
                ),
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
            ),
            const SizedBox(height: 12),
            if (_isSearching)
              const Center(child: CircularProgressIndicator())
            else if (_searchResult != null)
              _UserPreview(
                profile: _searchResult!,
                isSelf: _searchResult!.id == user.uid,
                isSending: _isSending,
                onOpen: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        FriendProfileScreen(userId: _searchResult!.id),
                  ),
                ),
                onSendRequest: () => _sendRequest(user.uid, _searchResult!.id),
              )
            else if (_searchMessage != null)
              Text(_searchMessage!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 24),
            Text(
              'Friends list',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            StreamBuilder<List<FriendModel>>(
              stream: _service.watchFriends(user.uid),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                final friends = snapshot.data ?? [];
                if (friends.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: Text('No friends yet.')),
                  );
                }

                return Column(
                  children: friends
                      .map(
                        (friend) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundImage: friend.profilePictureUrl.isNotEmpty
                                ? NetworkImage(friend.profilePictureUrl)
                                : null,
                            child: friend.profilePictureUrl.isEmpty
                                ? Text(
                                    friend.name.isNotEmpty
                                        ? friend.name[0].toUpperCase()
                                        : '?',
                                  )
                                : null,
                          ),
                          title: Text(friend.name),
                          subtitle: Text(friend.email),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => FriendProfileScreen(
                                userId: friend.friendUserId,
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _UserPreview extends StatelessWidget {
  final UserProfileModel profile;
  final bool isSelf;
  final bool isSending;
  final VoidCallback onOpen;
  final VoidCallback onSendRequest;

  const _UserPreview({
    required this.profile,
    required this.isSelf,
    required this.isSending,
    required this.onOpen,
    required this.onSendRequest,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundImage: profile.profilePictureUrl.isNotEmpty
              ? NetworkImage(profile.profilePictureUrl)
              : null,
          child: profile.profilePictureUrl.isEmpty
              ? Text(
                  profile.name.isNotEmpty ? profile.name[0].toUpperCase() : '?',
                )
              : null,
        ),
        title: Text(profile.name.isEmpty ? profile.email : profile.name),
        subtitle: Text(profile.email),
        onTap: onOpen,
        trailing: isSelf
            ? const Text('You')
            : TextButton(
                onPressed: isSending ? null : onSendRequest,
                child: Text(isSending ? 'Sending' : 'Add'),
              ),
      ),
    );
  }
}
