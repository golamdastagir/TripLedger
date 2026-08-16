import 'package:cloud_firestore/cloud_firestore.dart';

enum LedgerEntryType { contribution, expense }

class LedgerEntry {
  final String id;
  final String tripId;
  final LedgerEntryType type;
  final double amount;
  final String? memberId;
  final String? memberName;
  final String? category;
  final String? note;
  final DateTime createdAt;

  const LedgerEntry({
    required this.id,
    this.tripId = '',
    required this.type,
    required this.amount,
    this.memberId,
    this.memberName,
    this.category,
    this.note,
    required this.createdAt,
  });

  factory LedgerEntry.fromDocument(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return LedgerEntry(
      id: doc.id,
      tripId: data['tripId'] as String? ?? '',
      type:
          _parseType(data['type'] as String?, allowInvalid: true) ??
          LedgerEntryType.expense,
      amount: _toDouble(data['amount']),
      memberId: data['memberId'] as String?,
      memberName: data['memberName'] as String?,
      category: data['category'] as String?,
      note: data['note'] as String?,
      createdAt: _parseDateTime(data['createdAt']),
    );
  }

  static LedgerEntry? tryParse(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final type = _parseType(data['type'] as String?, allowInvalid: false);
    if (type == null) {
      return null;
    }

    final amount = _toDouble(data['amount']);
    if (amount <= 0) {
      return null;
    }

    final createdAt = _parseDateTime(data['createdAt']);
    return LedgerEntry(
      id: doc.id,
      tripId: data['tripId'] as String? ?? '',
      type: type,
      amount: amount,
      memberId: data['memberId'] as String?,
      memberName: data['memberName'] as String?,
      category: data['category'] as String?,
      note: data['note'] as String?,
      createdAt: createdAt,
    );
  }

  static LedgerEntryType? _parseType(
    String? value, {
    required bool allowInvalid,
  }) {
    if (value == null) {
      return allowInvalid ? LedgerEntryType.expense : null;
    }

    for (final type in LedgerEntryType.values) {
      if (type.name == value) {
        return type;
      }
    }
    return allowInvalid ? LedgerEntryType.expense : null;
  }

  static double _toDouble(Object? value) {
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is num) return value.toDouble();
    if (value is String) {
      return double.tryParse(value) ?? 0.0;
    }
    return 0.0;
  }

  static DateTime _parseDateTime(Object? value) {
    if (value is DateTime) return value;
    if (value is Timestamp) return value.toDate();
    if (value is String) {
      return DateTime.tryParse(value) ?? DateTime.now();
    }
    return DateTime.now();
  }
}
