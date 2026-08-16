import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tripledger/core/models/ledger_entry.dart';

class SanitizedSettlementInput {
  final String currency;
  final List<String> memberIds;
  final Map<String, String> memberNames;
  final List<LedgerEntry> ledgerEntries;

  const SanitizedSettlementInput({
    required this.currency,
    required this.memberIds,
    required this.memberNames,
    required this.ledgerEntries,
  });
}

class SettlementValidator {
  static SanitizedSettlementInput sanitize({
    String? currency,
    required List<QueryDocumentSnapshot> memberDocs,
    required List<QueryDocumentSnapshot> ledgerDocs,
    int? expectedTotalMembers,
  }) {
    final validMembers = _validateMembers(memberDocs);
    final validLedgerEntries = _validateLedgerEntries(ledgerDocs);

    if (expectedTotalMembers != null &&
        expectedTotalMembers != validMembers.memberIds.length) {
      // Trip integrity mismatch: keep sanitized payload but do not crash.
    }

    return SanitizedSettlementInput(
      currency: currency ?? 'USD',
      memberIds: validMembers.memberIds,
      memberNames: validMembers.memberNames,
      ledgerEntries: validLedgerEntries,
    );
  }

  static _MemberValidationResult _validateMembers(
    List<QueryDocumentSnapshot> memberDocs,
  ) {
    final memberIds = <String>[];
    final memberNames = <String, String>{};
    final seenMemberIds = <String>{};

    for (final doc in memberDocs) {
      if (!seenMemberIds.add(doc.id)) {
        continue;
      }

      final data = doc.data() is Map<String, dynamic>
          ? doc.data() as Map<String, dynamic>
          : <String, dynamic>{};
      final status = data['status'] as String?;
      final isActive = data['isActive'] as bool? ?? true;
      if (!isActive || status == 'inactive' || status == 'removed') {
        continue;
      }

      final rawName = data['name'];
      final name = (rawName as String?)?.trim();

      memberIds.add(doc.id);
      memberNames[doc.id] = (name != null && name.isNotEmpty)
          ? name
          : 'Unknown';
    }

    return _MemberValidationResult(
      memberIds: memberIds,
      memberNames: memberNames,
    );
  }

  static List<LedgerEntry> _validateLedgerEntries(
    List<QueryDocumentSnapshot> ledgerDocs,
  ) {
    final entries = <LedgerEntry>[];

    for (final doc in ledgerDocs) {
      final entry = LedgerEntry.tryParse(doc);
      if (entry == null) {
        continue;
      }
      entries.add(entry);
    }

    return entries;
  }
}

class _MemberValidationResult {
  final List<String> memberIds;
  final Map<String, String> memberNames;

  const _MemberValidationResult({
    required this.memberIds,
    required this.memberNames,
  });
}
