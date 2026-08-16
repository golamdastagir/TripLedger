import 'package:cloud_firestore/cloud_firestore.dart';

enum MemberRole { owner, admin, viewer }

enum TripMemberStatus { pending, active, inactive, removed }

class MemberModel {
  final String id;

  final String tripId;

  final String name;

  final String? email;

  final String? userId;

  final MemberRole role;

  final double contributed;

  final bool isActive;

  final TripMemberStatus status;

  final DateTime createdAt;

  const MemberModel({
    required this.id,
    this.tripId = '',
    required this.name,
    this.email,
    this.userId,
    required this.role,
    required this.contributed,
    required this.isActive,
    this.status = TripMemberStatus.active,
    required this.createdAt,
  });

  bool get isLinked => userId != null && userId!.isNotEmpty;
  bool get showViewerTag => isLinked;

  factory MemberModel.fromMap(String id, Map<String, dynamic> data) {
    return MemberModel(
      id: id,
      tripId: data['tripId'] as String? ?? '',
      name: data['name'] ?? '',
      email: data['email'],
      userId: data['userId'],
      role: MemberRole.values.firstWhere(
        (e) => e.name == (data['role'] ?? MemberRole.viewer.name),
        orElse: () => MemberRole.viewer,
      ),
      contributed: (data['contributed'] ?? data['deposited'] ?? 0).toDouble(),
      isActive:
          (data['status'] ?? '') == TripMemberStatus.removed.name ||
              (data['status'] ?? '') == TripMemberStatus.inactive.name
          ? false
          : data['isActive'] as bool? ?? true,
      status: TripMemberStatus.values.firstWhere(
        (e) =>
            e.name ==
            (data['status'] ??
                ((data['isActive'] as bool? ?? true)
                    ? TripMemberStatus.active.name
                    : TripMemberStatus.removed.name)),
        orElse: () => TripMemberStatus.active,
      ),
      createdAt: _parseDate(data['createdAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'tripId': tripId,
      'name': name,
      'email': email,
      'userId': userId,
      'role': role.name,
      'contributed': contributed,
      'isActive': isActive,
      'status': status.name,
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
