import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers/auth_provider.dart';
import '../../state/providers/theme_provider.dart';
import '../friends/friends_screen.dart';
import '../profile/profile_screen.dart';
import '../profile/user_profile_service.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = themeService.isDark;
    final user = ref.watch(authStateProvider).asData?.value;
    final profileService = UserProfileService();

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionTitle(context, 'Profile'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Profile'),
              subtitle: const Text('View and edit your account details'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const ProfileScreen())),
            ),
          ),
          Card(
            child: FutureBuilder<int>(
              future: user == null
                  ? Future.value(0)
                  : profileService.fetchFriendCount(user.uid),
              builder: (context, snapshot) {
                final count = snapshot.data ?? 0;
                return ListTile(
                  leading: const Icon(Icons.people_outline),
                  title: const Text('Friends'),
                  subtitle: Text('$count friends'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const FriendsScreen()),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          _sectionTitle(context, 'Appearance'),
          Card(
            child: SwitchListTile(
              title: const Text('Dark Mode'),
              subtitle: const Text('Use the darker TripLedger theme.'),
              value: isDark,
              onChanged: (value) => themeService.setDark(value),
            ),
          ),
          const SizedBox(height: 20),
          _sectionTitle(context, 'Trip Defaults'),
          const Card(
            child: ListTile(
              leading: Icon(Icons.payments_outlined),
              title: Text('Default currency'),
              subtitle: Text('Coming soon'),
            ),
          ),
          const SizedBox(height: 20),
          _sectionTitle(context, 'Notifications'),
          const Card(
            child: ListTile(
              leading: Icon(Icons.notifications_outlined),
              title: Text('Trip invites and settlement reminders'),
              subtitle: Text('Coming soon'),
            ),
          ),
          const SizedBox(height: 20),
          _sectionTitle(context, 'Data & Privacy'),
          const Card(
            child: ListTile(
              leading: Icon(Icons.lock_outline),
              title: Text('Export trip data'),
              subtitle: Text('Coming soon'),
            ),
          ),
          const SizedBox(height: 20),
          _sectionTitle(context, 'About'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('TripLedger'),
              subtitle: const Text('Group travel finance and coordination'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showAboutDialog(context),
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
              side: BorderSide(color: Theme.of(context).colorScheme.error),
            ),
            onPressed: () async {
              final navigator = Navigator.of(context);
              await ref.read(authServiceProvider).signOut();
              navigator.popUntil((route) => route.isFirst);
            },
            icon: const Icon(Icons.logout),
            label: const Text('Logout'),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('About TripLedger'),
        content: const SingleChildScrollView(
          child: Text(
            'TripLedger is a collaborative travel finance and trip management platform designed to make group travel simple, transparent, and stress-free.\n\n'
            'Create trips, manage budgets, track contributions and expenses, invite friends, monitor trip activities, and automatically calculate settlements—all in one place. Whether you\'re planning a weekend getaway or a multi-country adventure, TripLedger helps everyone stay organized and accountable without the hassle of spreadsheets or manual calculations.\n\n'
            'Travel together. Track together. Settle fairly.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
