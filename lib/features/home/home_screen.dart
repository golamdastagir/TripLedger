import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/ledger_entry.dart';
import '../../core/settlement/settlement_engine.dart';
import '../../core/utils/formatters.dart' as app_formatters;
import '../../data/models/member_model.dart';
import '../../data/models/trip_model.dart';
import '../../data/repositories/trip_repository.dart';
import '../../state/providers/auth_provider.dart';
import '../../state/providers/trip_provider.dart';
import '../friends/friend_model.dart';
import '../friends/friend_service.dart';
import '../invitations/invitation_model.dart';
import '../invitations/invitation_service.dart';
import '../profile/user_profile_model.dart';
import '../profile/user_profile_service.dart';
import '../trips/trip_dashboard_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final VoidCallback? onViewAllTrips;

  const HomeScreen({super.key, this.onViewAllTrips});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  Future<_HomeData>? _homeFuture;
  String? _loadedUserId;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).asData?.value;
    if (user == null) {
      return const Center(child: Text('Please sign in.'));
    }

    if (_loadedUserId != user.uid) {
      _homeFuture = _loadHomeData(ref, user.uid, user.email);
      _loadedUserId = user.uid;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Home')),
      body: FutureBuilder<_HomeData>(
        future: _homeFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data ?? _HomeData.empty();
          final profile = data.profile;
          final displayName = profile?.name.isNotEmpty == true
              ? profile!.name
              : user.displayName ?? user.email ?? 'Traveler';
          final tripRepository = ref.read(tripRepositoryProvider);

          return RefreshIndicator(
            onRefresh: () async {
              setState(() {
                _homeFuture = _loadHomeData(ref, user.uid, user.email);
              });
              await _homeFuture;
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                _GreetingCard(name: displayName, profile: profile),
                const SizedBox(height: 16),
                _StatsGrid(data: data),
                const SizedBox(height: 20),
                _RecentTrips(
                  trips: data.recentTrips,
                  onViewAllTrips: widget.onViewAllTrips,
                ),
                const SizedBox(height: 20),
                FutureBuilder<_SettlementHomeSummary>(
                  future: _buildSettlementSummary(
                    uid: user.uid,
                    email: user.email,
                    trips: data.allTrips,
                    tripRepository: tripRepository,
                  ),
                  builder: (context, summarySnapshot) {
                    return _SettlementSummary(
                      summary:
                          summarySnapshot.data ??
                          _SettlementHomeSummary(
                            owes: 0,
                            owed: 0,
                            currency: data.allTrips.isEmpty
                                ? 'USD'
                                : data.allTrips.first.currency,
                          ),
                      isLoading:
                          summarySnapshot.connectionState ==
                          ConnectionState.waiting,
                    );
                  },
                ),
                const SizedBox(height: 20),
                _PendingActions(
                  friendRequests: data.friendRequests,
                  invitations: data.invitations,
                  userId: user.uid,
                ),
                const SizedBox(height: 20),
                FutureBuilder<List<LedgerEntry>>(
                  future: _loadRecentActivity(data.allTrips.take(5).toList()),
                  builder: (context, activitySnapshot) {
                    return _RecentActivity(
                      entries: activitySnapshot.data ?? [],
                      isLoading:
                          activitySnapshot.connectionState ==
                          ConnectionState.waiting,
                    );
                  },
                ),
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<_HomeData> _loadHomeData(
    WidgetRef ref,
    String uid,
    String? email,
  ) async {
    final profileService = UserProfileService();
    final friendService = FriendService();
    final invitationService = InvitationService();
    final userTripService = ref.read(userTripServiceProvider);

    final profile = await _safe<UserProfileModel?>(
      () => profileService.fetchProfile(uid),
      null,
    );
    final trips = await _safe<List<TripModel>>(
      () => userTripService.getMyTrips(uid: uid, email: email),
      <TripModel>[],
    );
    trips.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final friends = await _safe(
      () => friendService.fetchFriends(uid),
      <FriendModel>[],
    );
    final friendRequests = await _safe(
      () => friendService.fetchIncomingRequests(uid),
      <FriendRequestModel>[],
    );
    final invitations = email == null
        ? <InvitationModel>[]
        : await _safe(
            () => invitationService.fetchPendingInvitationsForUser(
              userId: uid,
              email: email,
            ),
            <InvitationModel>[],
          );

    return _HomeData(
      profile: profile,
      activeTripsCount: trips
          .where((trip) => trip.status != TripStatus.archived)
          .length,
      friendsCount: friends.length,
      pendingFriendRequestsCount: friendRequests.length,
      pendingInvitationsCount: invitations.length,
      recentTrips: trips.take(3).toList(),
      allTrips: trips,
      friendRequests: friendRequests,
      invitations: invitations,
    );
  }

  Future<T> _safe<T>(Future<T> Function() loader, T fallback) async {
    try {
      return await loader();
    } catch (_) {
      return fallback;
    }
  }

  Future<_SettlementHomeSummary> _buildSettlementSummary({
    required String uid,
    required String? email,
    required List<TripModel> trips,
    required TripRepository tripRepository,
  }) async {
    var owes = 0.0;
    var owed = 0.0;
    var currency = trips.isEmpty ? 'USD' : trips.first.currency;

    for (final trip in trips) {
      try {
        final members = await tripRepository.getTripMembers(trip.id);
        MemberModel? matchingMember;
        for (final member in members) {
          final emailMatches =
              email != null &&
              member.email?.toLowerCase().trim() == email.toLowerCase().trim();
          if (member.userId == uid || emailMatches) {
            matchingMember = member;
            break;
          }
        }
        if (matchingMember == null) continue;

        final engine = await SettlementEngine.fromTripId(trip.id);
        final result = engine.calculate();
        currency = result.currency;
        final matchingBalances = result.balances.where(
          (item) => item.memberId == matchingMember!.id,
        );
        final balance = matchingBalances.isEmpty
            ? null
            : matchingBalances.first;
        if (balance == null) continue;
        if (balance.netBalance < 0) {
          owes += balance.netBalance.abs();
        } else {
          owed += balance.netBalance;
        }
      } catch (_) {
        continue;
      }
    }

    return _SettlementHomeSummary(owes: owes, owed: owed, currency: currency);
  }

  Future<List<LedgerEntry>> _loadRecentActivity(List<TripModel> trips) async {
    final entries = <LedgerEntry>[];
    for (final trip in trips) {
      final snapshot = await FirebaseFirestore.instance
          .collection('trips')
          .doc(trip.id)
          .collection('ledger')
          .orderBy('createdAt', descending: true)
          .limit(4)
          .get();
      entries.addAll(snapshot.docs.map(LedgerEntry.fromDocument));
    }

    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries.take(8).toList();
  }
}

class _GreetingCard extends StatelessWidget {
  final String name;
  final UserProfileModel? profile;

  const _GreetingCard({required this.name, required this.profile});

  @override
  Widget build(BuildContext context) {
    final firstName = name.split(' ').first;
    final photoUrl = profile?.profilePictureUrl ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundImage: photoUrl.isNotEmpty
                  ? NetworkImage(photoUrl)
                  : null,
              child: photoUrl.isEmpty
                  ? Text(
                      firstName.isNotEmpty ? firstName[0].toUpperCase() : '?',
                    )
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Welcome back, $firstName',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text('Here is your TripLedger snapshot.'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  final _HomeData data;

  const _StatsGrid({required this.data});

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.8,
      children: [
        _StatCard(label: 'Active Trips', value: '${data.activeTripsCount}'),
        _StatCard(label: 'Friends', value: '${data.friendsCount}'),
        _StatCard(
          label: 'Friend Requests',
          value: '${data.pendingFriendRequestsCount}',
        ),
        _StatCard(
          label: 'Trip Invites',
          value: '${data.pendingInvitationsCount}',
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;

  const _StatCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 6),
            Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentTrips extends StatelessWidget {
  final List<TripModel> trips;
  final VoidCallback? onViewAllTrips;

  const _RecentTrips({required this.trips, this.onViewAllTrips});

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'Recent Trips',
      trailing: TextButton(
        onPressed: onViewAllTrips,
        child: const Text('View All Trips'),
      ),
      child: trips.isEmpty
          ? const Text('No trips yet.')
          : Column(
              children: trips
                  .map(
                    (trip) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(trip.name),
                      subtitle: Text(trip.destination),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => TripDashboardScreen(tripId: trip.id),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
    );
  }
}

class _SettlementSummary extends StatelessWidget {
  final _SettlementHomeSummary summary;
  final bool isLoading;

  const _SettlementSummary({required this.summary, this.isLoading = false});

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'Settlement Summary',
      trailing: isLoading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      child: AnimatedOpacity(
        opacity: isLoading ? 0.55 : 1,
        duration: const Duration(milliseconds: 180),
        child: Row(
          children: [
            Expanded(
              child: _AmountBlock(
                label: 'You owe',
                value: app_formatters.formatMoney(
                  summary.owes,
                  summary.currency,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _AmountBlock(
                label: 'Owed to you',
                value: app_formatters.formatMoney(
                  summary.owed,
                  summary.currency,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AmountBlock extends StatelessWidget {
  final String label;
  final String value;

  const _AmountBlock({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _PendingActions extends StatelessWidget {
  final List<FriendRequestModel> friendRequests;
  final List<InvitationModel> invitations;
  final String userId;

  const _PendingActions({
    required this.friendRequests,
    required this.invitations,
    required this.userId,
  });

  @override
  Widget build(BuildContext context) {
    final friendService = FriendService();
    final invitationService = InvitationService();
    return _SectionCard(
      title: 'Pending Actions',
      child: friendRequests.isEmpty && invitations.isEmpty
          ? const Text('Nothing pending.')
          : Column(
              children: [
                ...friendRequests.map(
                  (request) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          request.fromName.isEmpty
                              ? request.fromEmail.isEmpty
                                    ? 'Unknown traveler'
                                    : request.fromEmail
                              : request.fromName,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          request.fromEmail.isEmpty
                              ? 'Friend request'
                              : 'Friend request from ${request.fromEmail}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () =>
                                    friendService.declineRequest(request.id),
                                child: const Text('Decline'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () =>
                                    friendService.acceptRequest(request),
                                child: const Text('Accept'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                ...invitations.map(
                  (invite) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Trip invitation',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Invited by ${invite.invitedBy}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () =>
                                    invitationService.declineInvitation(
                                      tripId: invite.tripId,
                                      inviteId: invite.id,
                                    ),
                                child: const Text('Decline'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () =>
                                    invitationService.acceptInvitation(
                                      tripId: invite.tripId,
                                      inviteId: invite.id,
                                      userId: userId,
                                    ),
                                child: const Text('Accept'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _RecentActivity extends StatelessWidget {
  final List<LedgerEntry> entries;
  final bool isLoading;

  const _RecentActivity({required this.entries, this.isLoading = false});

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'Recent Activity',
      trailing: isLoading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      child: entries.isEmpty
          ? Text(
              isLoading
                  ? 'Loading recent activity...'
                  : 'No recent financial activity.',
            )
          : Column(
              children: entries
                  .map(
                    (entry) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        entry.type == LedgerEntryType.expense
                            ? Icons.receipt_long
                            : Icons.account_balance_wallet,
                      ),
                      title: Text(
                        entry.type == LedgerEntryType.expense
                            ? entry.category ?? 'Expense'
                            : entry.memberName ?? 'Contribution',
                      ),
                      subtitle: Text(
                        app_formatters.formatDateTime(entry.createdAt),
                      ),
                      trailing: Text(
                        entry.amount.toStringAsFixed(2),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  )
                  .toList(),
            ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;

  const _SectionCard({required this.title, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _HomeData {
  final UserProfileModel? profile;
  final int activeTripsCount;
  final int friendsCount;
  final int pendingFriendRequestsCount;
  final int pendingInvitationsCount;
  final List<TripModel> recentTrips;
  final List<TripModel> allTrips;
  final List<FriendRequestModel> friendRequests;
  final List<InvitationModel> invitations;

  const _HomeData({
    required this.profile,
    required this.activeTripsCount,
    required this.friendsCount,
    required this.pendingFriendRequestsCount,
    required this.pendingInvitationsCount,
    required this.recentTrips,
    required this.allTrips,
    required this.friendRequests,
    required this.invitations,
  });

  factory _HomeData.empty() {
    return const _HomeData(
      profile: null,
      activeTripsCount: 0,
      friendsCount: 0,
      pendingFriendRequestsCount: 0,
      pendingInvitationsCount: 0,
      recentTrips: [],
      allTrips: [],
      friendRequests: [],
      invitations: [],
    );
  }
}

class _SettlementHomeSummary {
  final double owes;
  final double owed;
  final String currency;

  const _SettlementHomeSummary({
    required this.owes,
    required this.owed,
    required this.currency,
  });
}
