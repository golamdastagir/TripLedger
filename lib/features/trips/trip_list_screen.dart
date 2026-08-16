import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/formatters.dart';
import '../../data/models/trip_model.dart';
import '../../state/providers/auth_provider.dart';
import '../../state/providers/theme_provider.dart';
import '../../state/providers/trip_provider.dart';
import '../friends/friend_requests_screen.dart';
import '../friends/friends_screen.dart';
import '../profile/profile_screen.dart';
import '../settings/settings_screen.dart';
import '../profile/user_profile_service.dart';
import 'create_trip_screen.dart';
import 'trip_dashboard_screen.dart';

class TripListScreen extends ConsumerStatefulWidget {
  final bool showAppBarMenu;

  const TripListScreen({super.key, this.showAppBarMenu = true});

  @override
  ConsumerState<TripListScreen> createState() => _TripListScreenState();
}

class _TripListScreenState extends ConsumerState<TripListScreen> {
  Future<List<TripModel>>? _tripsFuture;
  String? _loadedUserId;
  String? _loadedEmail;

  @override
  void initState() {
    super.initState();
    themeService.addListener(_handleThemeChanged);
  }

  @override
  void dispose() {
    themeService.removeListener(_handleThemeChanged);
    super.dispose();
  }

  void _handleThemeChanged() {
    if (!mounted) return;
    setState(() {
      if (_loadedUserId != null) {
        _tripsFuture = ref
            .read(userTripServiceProvider)
            .getMyTrips(uid: _loadedUserId!, email: _loadedEmail);
      }
    });
  }

  Future<void> _refreshTrips(String uid, String? email) async {
    setState(() {
      _tripsFuture = ref
          .read(userTripServiceProvider)
          .getMyTrips(uid: uid, email: email);
    });
    await _tripsFuture;
  }

  Future<int> _fetchMemberCount(WidgetRef ref, String tripId) async {
    return ref.read(tripRepositoryProvider).getMemberCount(tripId);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final user = authState.asData?.value;

    return Scaffold(
      appBar: AppBar(
        title: user == null
            ? const Text('Your Trips')
            : StreamBuilder(
                stream: UserProfileService().watchProfile(user.uid),
                builder: (context, snapshot) {
                  final displayName =
                      snapshot.data?.name ?? user.displayName ?? '';
                  final lastName = displayName
                      .split(' ')
                      .where((part) => part.isNotEmpty)
                      .toList()
                      .lastWhere(
                        (part) => part.isNotEmpty,
                        orElse: () => 'Your',
                      );
                  final title = lastName == 'Your'
                      ? 'Your Trips'
                      : "$lastName's Trips";
                  return Text(title);
                },
              ),
        actions: [
          if (widget.showAppBarMenu)
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'profile') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ProfileScreen()),
                  );
                } else if (value == 'friends') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const FriendsScreen()),
                  );
                } else if (value == 'friendRequests') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const FriendRequestsScreen(),
                    ),
                  );
                } else if (value == 'settings') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                }
              },
              itemBuilder: (context) {
                return const [
                  PopupMenuItem(value: 'profile', child: Text('Profile')),
                  PopupMenuItem(value: 'friends', child: Text('Friends')),
                  PopupMenuItem(
                    value: 'friendRequests',
                    child: Text('Friend Requests'),
                  ),
                  PopupMenuItem(value: 'settings', child: Text('Settings')),
                ];
              },
            ),
        ],
      ),
      body: authState.when(
        data: (user) {
          if (user == null) {
            return const Center(
              child: Text(
                'Please sign in to see your trips.',
                textAlign: TextAlign.center,
              ),
            );
          }

          if (_loadedUserId != user.uid) {
            _tripsFuture = ref
                .read(userTripServiceProvider)
                .getMyTrips(uid: user.uid, email: user.email);
            _loadedUserId = user.uid;
            _loadedEmail = user.email;
          }

          return FutureBuilder<List<TripModel>>(
            future: _tripsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return RefreshIndicator(
                  onRefresh: () => _refreshTrips(user.uid, user.email),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: SizedBox(
                      height: MediaQuery.of(context).size.height * 0.7,
                      child: Center(
                        child: Text(
                          'Unable to load trips: ${snapshot.error}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                );
              }

              final trips = snapshot.data ?? [];
              if (trips.isEmpty) {
                return RefreshIndicator(
                  onRefresh: () => _refreshTrips(user.uid, user.email),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: SizedBox(
                      height: MediaQuery.of(context).size.height * 0.7,
                      child: const Center(
                        child: Text(
                          "No trips yet.\nPull down to refresh or create your first trip!",
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                );
              }

              return RefreshIndicator(
                onRefresh: () => _refreshTrips(user.uid, user.email),
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: trips.length,
                  itemBuilder: (context, index) {
                    final trip = trips[index];
                    final name = trip.name;
                    final totalFund = trip.totalContributions;
                    final spent = trip.totalExpenses;
                    final currencyCode = trip.currency;
                    final totalFundText = formatMoney(totalFund, currencyCode);
                    final spentText = formatMoney(spent, currencyCode);
                    final onSurface = Theme.of(context).colorScheme.onSurface;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  TripDashboardScreen(tripId: trip.id),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      color: onSurface,
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Total Fund: $totalFundText',
                                style: TextStyle(
                                  color: onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Total Spent: $spentText',
                                style: TextStyle(color: onSurface),
                              ),
                              const SizedBox(height: 6),
                              FutureBuilder<int>(
                                future: _fetchMemberCount(ref, trip.id),
                                builder: (context, countSnapshot) {
                                  final membersText = countSnapshot.hasData
                                      ? countSnapshot.data.toString()
                                      : '-';
                                  return Text(
                                    'Members: $membersText',
                                    style: TextStyle(color: onSurface),
                                  );
                                },
                              ),
                              const SizedBox(height: 12),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            Center(child: Text('Unable to load authentication state.')),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final created = await Navigator.push<bool?>(
            context,
            MaterialPageRoute(builder: (_) => const CreateTripScreen()),
          );
          if (created == true && authState.asData?.value != null) {
            await _refreshTrips(
              authState.asData!.value!.uid,
              authState.asData!.value!.email,
            );
          }
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}
