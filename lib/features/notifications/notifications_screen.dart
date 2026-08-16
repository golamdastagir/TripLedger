import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/formatters.dart' as app_formatters;
import '../../state/providers/auth_provider.dart';
import '../../state/providers/trip_provider.dart';
import '../friends/friend_model.dart';
import '../friends/friend_service.dart';
import '../invitations/invitation_model.dart';
import '../invitations/invitation_service.dart';
import '../user_mapping/user_trip_service.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final _friendService = FriendService();
  final _invitationService = InvitationService();
  Future<_NotificationData>? _future;
  String? _loadedUserId;

  Future<_NotificationData> _load(String uid, String? email) async {
    final userTripService = UserTripService();
    final friendRequests = await _safe(
      () => _friendService.fetchIncomingRequests(uid),
      <FriendRequestModel>[],
    );
    final invitations = email == null
        ? <InvitationModel>[]
        : await _safe(
            () => _invitationService.fetchPendingInvitationsForUser(
              userId: uid,
              email: email,
            ),
            <InvitationModel>[],
          );
    final trips = await _safe(
      () => userTripService.getMyTrips(uid: uid, email: email),
      <dynamic>[],
    );
    final activity = await _loadRecentActivity(
      trips.map((trip) => trip.id as String).take(8).toList(),
      uid,
    );

    return _NotificationData(
      friendRequests: friendRequests,
      invitations: invitations,
      tripActivity: activity,
    );
  }

  Future<T> _safe<T>(Future<T> Function() loader, T fallback) async {
    try {
      return await loader();
    } catch (_) {
      return fallback;
    }
  }

  Future<List<_TripActivityItem>> _loadRecentActivity(
    List<String> tripIds,
    String currentUserId,
  ) async {
    final items = <_TripActivityItem>[];
    for (final tripId in tripIds) {
      final trip = await ref.read(tripRepositoryProvider).tripDoc(tripId).get();
      final tripName = trip.data()?['name'] as String? ?? 'Trip';
      final snapshot = await FirebaseFirestore.instance
          .collection('trips')
          .doc(tripId)
          .collection('ledger')
          .orderBy('createdAt', descending: true)
          .limit(5)
          .get();

      for (final doc in snapshot.docs) {
        final data = doc.data();
        final createdBy = data['createdByUserId'] as String? ?? '';
        if (createdBy.isNotEmpty && createdBy == currentUserId) continue;
        items.add(
          _TripActivityItem(
            tripName: tripName,
            title: data['type'] == 'expense'
                ? '${data['category'] ?? 'Expense'} added'
                : '${data['memberName'] ?? 'Contribution'} contributed',
            subtitle: data['createdByName'] as String? ?? '',
            createdAt: data['createdAt'],
          ),
        );
      }
    }

    items.sort((a, b) => b.date.compareTo(a.date));
    return items.take(12).toList();
  }

  Future<void> _refresh(String uid, String? email) async {
    setState(() {
      _future = _load(uid, email);
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).asData?.value;
    if (user == null) {
      return const Scaffold(
        body: Center(child: Text('Please sign in to view notifications.')),
      );
    }

    if (_loadedUserId != user.uid) {
      _loadedUserId = user.uid;
      _future = _load(user.uid, user.email);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: FutureBuilder<_NotificationData>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data ?? _NotificationData.empty();
          return RefreshIndicator(
            onRefresh: () => _refresh(user.uid, user.email),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                _Section(
                  title: 'Friend Requests',
                  emptyText: 'No pending friend requests.',
                  children: data.friendRequests
                      .map(
                        (request) => _FriendRequestCard(
                          request: request,
                          onAccept: () async {
                            await _friendService.acceptRequest(request);
                            await _refresh(user.uid, user.email);
                          },
                          onDecline: () async {
                            await _friendService.declineRequest(request.id);
                            await _refresh(user.uid, user.email);
                          },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 20),
                _Section(
                  title: 'Trip Requests',
                  emptyText: 'No pending trip invitations.',
                  children: data.invitations
                      .map(
                        (invite) => _TripInviteCard(
                          invite: invite,
                          onAccept: () async {
                            await _invitationService.acceptInvitation(
                              tripId: invite.tripId,
                              inviteId: invite.id,
                              userId: user.uid,
                            );
                            await _refresh(user.uid, user.email);
                          },
                          onDecline: () async {
                            await _invitationService.declineInvitation(
                              tripId: invite.tripId,
                              inviteId: invite.id,
                            );
                            await _refresh(user.uid, user.email);
                          },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 20),
                _Section(
                  title: 'Trip Changes',
                  emptyText: 'No recent trip changes.',
                  children: data.tripActivity
                      .map((item) => _TripActivityCard(item: item))
                      .toList(),
                ),
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final String emptyText;
  final List<Widget> children;

  const _Section({
    required this.title,
    required this.emptyText,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (children.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(emptyText),
            ),
          )
        else
          ...children,
      ],
    );
  }
}

class _FriendRequestCard extends StatelessWidget {
  final FriendRequestModel request;
  final Future<void> Function() onAccept;
  final Future<void> Function() onDecline;

  const _FriendRequestCard({
    required this.request,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final title = request.fromName.isEmpty
        ? request.fromEmail.isEmpty
              ? 'Unknown traveler'
              : request.fromEmail
        : request.fromName;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              request.fromEmail.isEmpty ? 'Friend request' : request.fromEmail,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onDecline,
                    child: const Text('Decline'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: onAccept,
                    child: const Text('Accept'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TripInviteCard extends StatelessWidget {
  final InvitationModel invite;
  final Future<void> Function() onAccept;
  final Future<void> Function() onDecline;

  const _TripInviteCard({
    required this.invite,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Trip invitation',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text('Invited by ${invite.invitedBy}'),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onDecline,
                    child: const Text('Decline'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: onAccept,
                    child: const Text('Accept'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TripActivityCard extends StatelessWidget {
  final _TripActivityItem item;

  const _TripActivityCard({required this.item});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.notifications_outlined),
        title: Text(item.title),
        subtitle: Text(
          [
            item.tripName,
            if (item.subtitle.isNotEmpty) item.subtitle,
            app_formatters.formatDateTime(item.date),
          ].join(' - '),
        ),
      ),
    );
  }
}

class _NotificationData {
  final List<FriendRequestModel> friendRequests;
  final List<InvitationModel> invitations;
  final List<_TripActivityItem> tripActivity;

  const _NotificationData({
    required this.friendRequests,
    required this.invitations,
    required this.tripActivity,
  });

  factory _NotificationData.empty() {
    return const _NotificationData(
      friendRequests: [],
      invitations: [],
      tripActivity: [],
    );
  }
}

class _TripActivityItem {
  final String tripName;
  final String title;
  final String subtitle;
  final Object? createdAt;

  const _TripActivityItem({
    required this.tripName,
    required this.title,
    required this.subtitle,
    required this.createdAt,
  });

  DateTime get date {
    final value = createdAt;
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return DateTime.fromMillisecondsSinceEpoch(0);
  }
}
