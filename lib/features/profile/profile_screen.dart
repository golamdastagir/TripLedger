import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../state/providers/auth_provider.dart';
import '../friends/friend_service.dart';
import 'user_profile_model.dart';
import 'user_profile_service.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  final String? userId;
  final bool showAppBar;

  const ProfileScreen({super.key, this.userId, this.showAppBar = true});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _service = UserProfileService();
  final _friendService = FriendService();

  final _nameController = TextEditingController();
  final _dobController = TextEditingController();
  final _bioController = TextEditingController();

  String? _loadedProfileId;
  String _profilePictureUrl = '';
  String _gender = '';
  bool _isSaving = false;
  bool _isSendingRequest = false;

  static const _genderOptions = [
    'Female',
    'Male',
    'Non-binary',
    'Prefer not to say',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _dobController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _syncControllers(UserProfileModel profile) {
    if (_loadedProfileId == profile.id) return;
    _loadedProfileId = profile.id;
    _nameController.text = profile.name;
    _profilePictureUrl = profile.profilePictureUrl;
    _dobController.text = profile.dateOfBirth;
    _gender = profile.gender;
    _bioController.text = profile.bio;
  }

  Future<void> _pickDateOfBirth(UserProfileModel profile) async {
    if (!mounted || profile.dateOfBirth.isNotEmpty) return;

    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 120),
      lastDate: DateTime(now.year - 5, now.month, now.day),
      initialDate: DateTime(now.year - 18, now.month, now.day),
    );

    if (picked == null || !mounted) return;
    setState(() {
      _dobController.text = DateFormat('yyyy-MM-dd').format(picked);
    });
  }

  Future<void> _save(UserProfileModel profile) async {
    setState(() {
      _isSaving = true;
    });

    try {
      await _service.updateProfile(
        profile.copyWith(
          name: _nameController.text.trim(),
          profilePictureUrl: profile.profilePictureUrl,
          dateOfBirth: profile.dateOfBirth.isNotEmpty
              ? profile.dateOfBirth
              : _dobController.text.trim(),
          gender: profile.gender.isNotEmpty ? profile.gender : _gender,
          bio: _bioController.text.trim(),
          updatedAt: DateTime.now(),
        ),
      );

      final user = ref.read(authServiceProvider).currentUser;
      if (user != null && user.uid == profile.id) {
        await user.updateDisplayName(_nameController.text.trim());
      }

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile saved.')));
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _sendFriendRequest(String fromUserId, String toUserId) async {
    setState(() {
      _isSendingRequest = true;
    });

    try {
      await _friendService.sendFriendRequest(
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
          _isSendingRequest = false;
        });
      }
    }
  }

  Future<void> _refreshProfile(String userId) async {
    await _service.fetchProfile(userId);
    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(authStateProvider).asData?.value;
    final profileUserId = widget.userId ?? currentUser?.uid;

    if (profileUserId == null) {
      return Scaffold(
        appBar: widget.showAppBar ? AppBar(title: const Text('Profile')) : null,
        body: const Center(child: Text('Please sign in to view a profile.')),
      );
    }

    final isOwnProfile = currentUser?.uid == profileUserId;

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(title: Text(isOwnProfile ? 'Profile' : 'User Profile'))
          : null,
      body: StreamBuilder<UserProfileModel?>(
        stream: _service.watchProfile(profileUserId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final profile = snapshot.data;
          if (profile == null) {
            return const Center(child: Text('Profile not found.'));
          }

          _syncControllers(profile);

          return RefreshIndicator(
            onRefresh: () => _refreshProfile(profile.id),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: CircleAvatar(
                    radius: 44,
                    backgroundImage: _profilePictureUrl.isNotEmpty
                        ? NetworkImage(_profilePictureUrl)
                        : null,
                    child: _profilePictureUrl.isEmpty
                        ? Text(
                            profile.name.isNotEmpty
                                ? profile.name[0].toUpperCase()
                                : '?',
                            style: const TextStyle(fontSize: 28),
                          )
                        : null,
                  ),
                ),
                if (isOwnProfile) ...[
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      _profilePictureUrl.isEmpty
                          ? 'No profile photo is available from your sign-in provider.'
                          : 'Profile photo is synced from your sign-in provider.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                _field(
                  controller: _nameController,
                  label: 'Name',
                  enabled: isOwnProfile,
                ),
                const SizedBox(height: 12),
                _field(
                  controller: TextEditingController(text: profile.email),
                  label: 'Email',
                  enabled: false,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _dobController,
                  enabled: isOwnProfile && profile.dateOfBirth.isEmpty,
                  readOnly: true,
                  onTap: () => _pickDateOfBirth(profile),
                  decoration: InputDecoration(
                    labelText: 'Date of birth',
                    helperText: profile.dateOfBirth.isNotEmpty
                        ? 'Date of birth is permanently bound to this account.'
                        : 'Can only be set once.',
                    border: const OutlineInputBorder(),
                    suffixIcon: const Icon(Icons.calendar_month),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _gender.isEmpty ? null : _gender,
                  items: _genderOptions
                      .map(
                        (gender) => DropdownMenuItem(
                          value: gender,
                          child: Text(gender),
                        ),
                      )
                      .toList(),
                  onChanged: isOwnProfile && profile.gender.isEmpty
                      ? (value) {
                          setState(() {
                            _gender = value ?? '';
                          });
                        }
                      : null,
                  decoration: InputDecoration(
                    labelText: 'Gender',
                    helperText: profile.gender.isNotEmpty
                        ? 'Gender is permanently bound to this account.'
                        : 'Can only be set once.',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _bioController,
                  enabled: isOwnProfile,
                  minLines: 3,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Bio / notes',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),
                if (isOwnProfile)
                  ElevatedButton(
                    onPressed: _isSaving ? null : () => _save(profile),
                    child: Text(_isSaving ? 'Saving...' : 'Save Profile'),
                  )
                else if (currentUser != null)
                  ElevatedButton.icon(
                    onPressed: _isSendingRequest
                        ? null
                        : () => _sendFriendRequest(currentUser.uid, profile.id),
                    icon: const Icon(Icons.person_add),
                    label: Text(
                      _isSendingRequest ? 'Sending...' : 'Send Friend Request',
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required bool enabled,
  }) {
    return TextField(
      controller: controller,
      enabled: enabled,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(),
      ),
    );
  }
}
