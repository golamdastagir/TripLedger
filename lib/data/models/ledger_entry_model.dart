import 'package:cloud_firestore/cloud_firestore.dart';

enum LedgerEntryType { contribution, expense }

class LedgerEntryModel {
  final String id;

  final String tripId;

  final LedgerEntryType type;

  final double amount;

  final String category;

  final String note;

  final String memberId;

  final String memberName;

  final DateTime createdAt;

  const LedgerEntryModel({
    required this.id,
    required this.tripId,
    required this.type,
    required this.amount,
    required this.category,
    required this.note,
    required this.memberId,
    required this.memberName,
    required this.createdAt,
  });

  factory LedgerEntryModel.fromMap(String id, Map<String, dynamic> data) {
    return LedgerEntryModel(
      id: id,
      tripId: data['tripId'] ?? '',
      type: LedgerEntryType.values.firstWhere(
        (e) => e.name == (data['type'] ?? LedgerEntryType.expense.name),
        orElse: () => LedgerEntryType.expense,
      ),
      amount: (data['amount'] ?? 0).toDouble(),
      category: data['category'] ?? '',
      note: data['note'] ?? '',
      memberId: data['memberId'] ?? '',
      memberName: data['memberName'] ?? '',
      createdAt: _parseDateTime(data['createdAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'tripId': tripId,
      'type': type.name,
      'amount': amount,
      'category': category,
      'note': note,
      'memberId': memberId,
      'memberName': memberName,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  static DateTime _parseDateTime(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}
