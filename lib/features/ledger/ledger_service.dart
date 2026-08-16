import 'package:cloud_firestore/cloud_firestore.dart';

class LedgerService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _tripRef(String tripId) {
    return _firestore.collection('trips').doc(tripId);
  }

  CollectionReference<Map<String, dynamic>> _ledgerRef(String tripId) {
    return _tripRef(tripId).collection('ledger');
  }

  CollectionReference<Map<String, dynamic>> _memberRef(String tripId) {
    return _tripRef(tripId).collection('members');
  }

  Future<void> addExpense({
    required String tripId,
    required double amount,
    required String category,
    String note = '',
    DateTime? createdAt,
    String? createdByUserId,
    String? createdByName,
  }) async {
    if (amount <= 0) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Expense amount must be greater than zero',
      );
    }

    final tripSnapshot = await _tripRef(tripId).get();
    if (!tripSnapshot.exists) {
      throw StateError('Trip not found for id $tripId');
    }

    final batch = _firestore.batch();
    final ledgerDoc = _ledgerRef(tripId).doc();
    final entryData = {
      'tripId': tripId,
      'type': 'expense',
      'amount': amount,
      'category': category,
      'memberId': '',
      'memberName': '',
      'note': note,
      'createdByUserId': createdByUserId ?? '',
      'createdByName': createdByName ?? '',
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt)
          : FieldValue.serverTimestamp(),
    };

    batch.set(ledgerDoc, entryData);
    batch.update(_tripRef(tripId), {
      'totalExpenses': FieldValue.increment(amount),
    });

    await batch.commit();
  }

  Future<void> addContribution({
    required String tripId,
    required String memberId,
    required String memberName,
    required double amount,
    DateTime? createdAt,
    String? createdByUserId,
    String? createdByName,
  }) async {
    if (amount <= 0) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Contribution amount must be greater than zero',
      );
    }

    final tripSnapshot = await _tripRef(tripId).get();
    if (!tripSnapshot.exists) {
      throw StateError('Trip not found for id $tripId');
    }

    final memberSnapshot = await _memberRef(tripId).doc(memberId).get();
    if (!memberSnapshot.exists) {
      throw StateError('Member not found for id $memberId');
    }

    final batch = _firestore.batch();
    final ledgerDoc = _ledgerRef(tripId).doc();
    final entryData = {
      'tripId': tripId,
      'type': 'contribution',
      'memberId': memberId,
      'memberName': memberName,
      'amount': amount,
      'category': '',
      'note': '',
      'createdByUserId': createdByUserId ?? '',
      'createdByName': createdByName ?? '',
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt)
          : FieldValue.serverTimestamp(),
    };

    batch.set(ledgerDoc, entryData);
    batch.update(_memberRef(tripId).doc(memberId), {
      'contributed': FieldValue.increment(amount),
    });
    batch.update(_tripRef(tripId), {
      'totalContributions': FieldValue.increment(amount),
    });

    await batch.commit();
  }

  Future<void> addContributionForAll({
    required String tripId,
    required double amount,
    DateTime? createdAt,
    String? createdByUserId,
    String? createdByName,
  }) async {
    if (amount <= 0) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Contribution amount must be greater than zero',
      );
    }

    final tripSnapshot = await _tripRef(tripId).get();
    if (!tripSnapshot.exists) {
      throw StateError('Trip not found for id $tripId');
    }

    final membersSnapshot = await _memberRef(tripId).get();
    final activeMembers = membersSnapshot.docs.where((doc) {
      final data = doc.data();
      final status = data['status'] as String?;
      final isActive = data['isActive'] as bool? ?? true;
      return isActive && status != 'inactive' && status != 'removed';
    }).toList();

    if (activeMembers.isEmpty) {
      throw StateError('No members found for trip $tripId');
    }

    final batch = _firestore.batch();
    final totalAmount = amount * activeMembers.length;

    for (final memberDoc in activeMembers) {
      final memberId = memberDoc.id;
      final memberName = memberDoc.data()['name'] as String? ?? '';
      final ledgerDoc = _ledgerRef(tripId).doc();

      batch.set(ledgerDoc, {
        'tripId': tripId,
        'type': 'contribution',
        'memberId': memberId,
        'memberName': memberName,
        'amount': amount,
        'category': '',
        'note': '',
        'createdByUserId': createdByUserId ?? '',
        'createdByName': createdByName ?? '',
        'createdAt': createdAt != null
            ? Timestamp.fromDate(createdAt)
            : FieldValue.serverTimestamp(),
      });

      batch.update(_memberRef(tripId).doc(memberId), {
        'contributed': FieldValue.increment(amount),
      });
    }

    batch.update(_tripRef(tripId), {
      'totalContributions': FieldValue.increment(totalAmount),
    });

    await batch.commit();
  }

  Future<void> updateExpense({
    required String tripId,
    required String ledgerId,
    required double amount,
    required String category,
    String note = '',
  }) async {
    if (amount <= 0) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Expense amount must be greater than zero',
      );
    }

    final ledgerDoc = _ledgerRef(tripId).doc(ledgerId);
    final snapshot = await ledgerDoc.get();
    if (!snapshot.exists) {
      throw StateError('Expense not found.');
    }

    final oldAmount = (snapshot.data()?['amount'] as num? ?? 0).toDouble();
    final diff = amount - oldAmount;
    final batch = _firestore.batch();
    batch.update(ledgerDoc, {
      'amount': amount,
      'category': category,
      'note': note,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (diff.abs() > 0.0001) {
      batch.update(_tripRef(tripId), {
        'totalExpenses': FieldValue.increment(diff),
      });
    }
    await batch.commit();
  }

  Future<void> updateContribution({
    required String tripId,
    required String ledgerId,
    required String memberId,
    required String memberName,
    required double amount,
  }) async {
    if (amount <= 0) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Contribution amount must be greater than zero',
      );
    }

    final ledgerDoc = _ledgerRef(tripId).doc(ledgerId);
    final snapshot = await ledgerDoc.get();
    if (!snapshot.exists) {
      throw StateError('Contribution not found.');
    }

    final data = snapshot.data() ?? {};
    final oldAmount = (data['amount'] as num? ?? 0).toDouble();
    final oldMemberId = data['memberId'] as String? ?? '';
    final diff = amount - oldAmount;
    final batch = _firestore.batch();

    batch.update(ledgerDoc, {
      'memberId': memberId,
      'memberName': memberName,
      'amount': amount,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    if (oldMemberId == memberId) {
      if (diff.abs() > 0.0001) {
        batch.update(_memberRef(tripId).doc(memberId), {
          'contributed': FieldValue.increment(diff),
        });
      }
    } else {
      if (oldMemberId.isNotEmpty) {
        batch.update(_memberRef(tripId).doc(oldMemberId), {
          'contributed': FieldValue.increment(-oldAmount),
        });
      }
      batch.update(_memberRef(tripId).doc(memberId), {
        'contributed': FieldValue.increment(amount),
      });
    }

    if (diff.abs() > 0.0001) {
      batch.update(_tripRef(tripId), {
        'totalContributions': FieldValue.increment(diff),
      });
    }

    await batch.commit();
  }

  Future<void> deleteLedgerEntry({
    required String tripId,
    required String ledgerId,
  }) async {
    final ledgerDoc = _ledgerRef(tripId).doc(ledgerId);
    final snapshot = await ledgerDoc.get();
    if (!snapshot.exists) {
      throw StateError('Ledger entry not found.');
    }

    final data = snapshot.data() ?? {};
    final type = data['type'] as String? ?? '';
    final amount = (data['amount'] as num? ?? 0).toDouble();
    final memberId = data['memberId'] as String? ?? '';

    final batch = _firestore.batch();
    batch.delete(ledgerDoc);

    if (type == 'expense') {
      batch.update(_tripRef(tripId), {
        'totalExpenses': FieldValue.increment(-amount),
      });
    } else if (type == 'contribution') {
      batch.update(_tripRef(tripId), {
        'totalContributions': FieldValue.increment(-amount),
      });
      if (memberId.isNotEmpty) {
        batch.update(_memberRef(tripId).doc(memberId), {
          'contributed': FieldValue.increment(-amount),
        });
      }
    } else {
      throw StateError('Unsupported ledger entry type.');
    }

    await batch.commit();
  }
}
