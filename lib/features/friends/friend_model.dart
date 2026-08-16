import 'package:cloud_firestore/cloud_firestore.dart';

class FriendModel {
  final String id;
  final String userId;
  final String friendUserId;
  final String name;
  final String email;
  final String profilePictureUrl;
  final DateTime createdAt;

  const FriendModel({
    required this.id,
    required this.userId,
    required this.friendUserId,
    required this.name,
    required this.email,
    required this.profilePictureUrl,
    required this.createdAt,
  });

  factory FriendModel.fromMap(String id, Map<String, dynamic> data) {
    return FriendModel(
      id: id,
      userId: data['userId'] as String? ?? '',
      friendUserId: data['friendUserId'] as String? ?? id,
      name: data['name'] as String? ?? '',
      email: data['email'] as String? ?? '',
      profilePictureUrl: data['profilePictureUrl'] as String? ?? '',
      createdAt: _parseDate(data['createdAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'friendUserId': friendUserId,
      'name': name,
      'email': email,
      'profilePictureUrl': profilePictureUrl,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  static DateTime _parseDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}

enum FriendRequestStatus { pending, accepted, declined }

class FriendRequestModel {
  final String id;
  final String fromUserId;
  final String toUserId;
  final FriendRequestStatus status;
  final DateTime createdAt;
  final String fromName;
  final String fromEmail;

  const FriendRequestModel({
    required this.id,
    required this.fromUserId,
    required this.toUserId,
    required this.status,
    required this.createdAt,
    this.fromName = '',
    this.fromEmail = '',
  });

  factory FriendRequestModel.fromMap(String id, Map<String, dynamic> data) {
    return FriendRequestModel(
      id: id,
      fromUserId: data['fromUserId'] as String? ?? '',
      toUserId: data['toUserId'] as String? ?? '',
      status: FriendRequestStatus.values.firstWhere(
        (status) =>
            status.name ==
            (data['status'] as String? ?? FriendRequestStatus.pending.name),
        orElse: () => FriendRequestStatus.pending,
      ),
      createdAt: FriendModel._parseDate(data['createdAt']),
      fromName: data['fromName'] as String? ?? '',
      fromEmail: data['fromEmail'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'fromUserId': fromUserId,
      'toUserId': toUserId,
      'status': status.name,
      'createdAt': Timestamp.fromDate(createdAt),
      'fromName': fromName,
      'fromEmail': fromEmail,
    };
  }
}
