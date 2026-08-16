import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers/auth_provider.dart';
import 'friend_model.dart';
import 'friend_service.dart';

class FriendRequestsScreen extends ConsumerWidget {
  const FriendRequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).asData?.value;
    final service = FriendService();

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Friend Requests')),
        body: const Center(child: Text('Please sign in to view requests.')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Friend Requests')),
      body: StreamBuilder<List<FriendRequestModel>>(
        stream: service.watchIncomingRequests(user.uid),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Could not load friend requests: ${snapshot.error}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final requests = snapshot.data ?? [];
          if (requests.isEmpty) {
            return const Center(child: Text('No pending friend requests.'));
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: requests.length,
            separatorBuilder: (context, index) => const Divider(),
            itemBuilder: (context, index) {
              final request = requests[index];
              return ListTile(
                title: Text(
                  request.fromName.isEmpty
                      ? request.fromEmail.isEmpty
                            ? 'Unknown traveler'
                            : request.fromEmail
                      : request.fromName,
                ),
                subtitle: Text(
                  request.fromEmail.isEmpty
                      ? 'Friend request'
                      : request.fromEmail,
                ),
                trailing: Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => service.declineRequest(request.id),
                      child: const Text('Decline'),
                    ),
                    ElevatedButton(
                      onPressed: () => service.acceptRequest(request),
                      child: const Text('Accept'),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
