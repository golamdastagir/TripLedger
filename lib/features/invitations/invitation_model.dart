import 'package:cloud_firestore/cloud_firestore.dart';

enum InvitationStatus { pending, accepted, declined }

class InvitationModel {
  final String id;
  final String tripId;
  final String email;
  final InvitationStatus status;
  final DateTime createdAt;
  final String invitedBy;

  const InvitationModel({
    required this.id,
    required this.tripId,
    required this.email,
    required this.status,
    required this.createdAt,
    required this.invitedBy,
  });

  bool get isPending => status == InvitationStatus.pending;
  bool get isAccepted => status == InvitationStatus.accepted;

  factory InvitationModel.fromMap(String id, Map<String, dynamic> data) {
    return InvitationModel(
      id: id,
      tripId: data['tripId'] ?? '',
      email: (data['email'] as String?)?.toLowerCase().trim() ?? '',
      status: InvitationStatus.values.firstWhere(
        (e) => e.name == (data['status'] ?? InvitationStatus.pending.name),
        orElse: () => InvitationStatus.pending,
      ),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      invitedBy: data['invitedBy'] ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'tripId': tripId,
      'email': email.toLowerCase().trim(),
      'status': status.name,
      'createdAt': Timestamp.fromDate(createdAt),
      'invitedBy': invitedBy,
    };
  }
}
