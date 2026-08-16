import 'package:flutter/material.dart';

import '../profile/profile_screen.dart' as user_profile;
import 'friend_model.dart';

class ProfileScreen extends StatelessWidget {
  final FriendModel friend;

  const ProfileScreen({super.key, required this.friend});

  @override
  Widget build(BuildContext context) {
    return user_profile.ProfileScreen(userId: friend.friendUserId);
  }
}
