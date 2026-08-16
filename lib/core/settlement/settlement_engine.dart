import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tripledger/core/models/ledger_entry.dart';
import 'package:tripledger/core/models/member_balance.dart';
import 'package:tripledger/core/models/settlement_transaction.dart';
import 'package:tripledger/core/settlement/settlement_validator.dart';

class SettlementEngine {
  final String currency;
  final List<String> memberIds;
  final Map<String, String> memberNames;
  final List<LedgerEntry> ledgerEntries;

  SettlementEngine({
    required this.currency,
    required this.memberIds,
    required this.memberNames,
    required this.ledgerEntries,
  });

  factory SettlementEngine.fromRawData({
    String? currency,
    required List<String> memberIds,
    required Map<String, String> memberNames,
    required List<LedgerEntry> ledgerEntries,
  }) {
    return SettlementEngine(
      currency: currency ?? 'USD',
      memberIds: memberIds,
      memberNames: memberNames,
      ledgerEntries: ledgerEntries,
    );
  }

  static Future<SettlementEngine> fromTripId(String tripId) async {
    final tripRef = FirebaseFirestore.instance.collection('trips').doc(tripId);
    final tripDoc = await tripRef.get();
    final tripData = tripDoc.data();
    final rawCurrency = tripData is Map<String, dynamic>
        ? tripData['baseCurrency'] ?? tripData['currency']
        : null;
    final currency = rawCurrency is String ? rawCurrency : 'USD';
    final rawTotalMembers = tripData is Map<String, dynamic>
        ? tripData['totalMembers']
        : null;
    final expectedTotalMembers = rawTotalMembers is int
        ? rawTotalMembers
        : null;

    final memberDocs = await tripRef.collection('members').get();
    final ledgerDocs = await tripRef.collection('ledger').get();

    final sanitized = SettlementValidator.sanitize(
      currency: currency,
      memberDocs: memberDocs.docs,
      ledgerDocs: ledgerDocs.docs,
      expectedTotalMembers: expectedTotalMembers,
    );

    return SettlementEngine(
      currency: sanitized.currency,
      memberIds: sanitized.memberIds,
      memberNames: sanitized.memberNames,
      ledgerEntries: sanitized.ledgerEntries,
    );
  }

  SettlementResult calculate() {
    if (memberIds.isEmpty) {
      return SettlementResult(
        totalExpense: 0,
        sharePerMember: 0,
        currency: currency,
        balances: const [],
        transactions: const [],
      );
    }

    final totalExpense = ledgerEntries
        .where((entry) => entry.type == LedgerEntryType.expense)
        .fold<double>(0.0, (acc, entry) => acc + entry.amount);
    final totalContribution = ledgerEntries
        .where((entry) => entry.type == LedgerEntryType.contribution)
        .fold<double>(0.0, (acc, entry) => acc + entry.amount);
    final cashRemaining = totalContribution - totalExpense;

    final sharePerMember = totalExpense / memberIds.length;
    final remainingSharePerMember = cashRemaining / memberIds.length;

    final contributions = <String, double>{};
    for (final memberId in memberIds) {
      contributions[memberId] = 0.0;
    }

    for (final entry in ledgerEntries) {
      if (entry.type == LedgerEntryType.contribution &&
          entry.memberId != null) {
        contributions[entry.memberId!] =
            (contributions[entry.memberId!] ?? 0.0) + entry.amount;
      }
    }

    final commonContributionTarget = _commonContributionTarget(
      contributions.values,
    );
    final targetPerMember = max(
      sharePerMember,
      commonContributionTarget ?? sharePerMember,
    );

    final balances = memberIds.map((memberId) {
      final name = memberNames[memberId] ?? '';
      final totalContributed = contributions[memberId] ?? 0.0;
      final netBalance = totalContributed - targetPerMember;

      return MemberBalance(
        memberId: memberId,
        name: name,
        totalContributed: totalContributed,
        totalShare: targetPerMember,
        netBalance: netBalance,
      );
    }).toList();

    final directTransactions = _settle(balances);
    final catchUpTransactions = _catchUpTransactions(
      balances,
      directTransactions,
    );
    final transactions = [...directTransactions, ...catchUpTransactions];
    final tripFundShortfalls = _tripFundShortfalls(balances);
    return SettlementResult(
      totalExpense: totalExpense,
      totalContribution: totalContribution,
      cashRemaining: cashRemaining,
      remainingSharePerMember: remainingSharePerMember,
      sharePerMember: targetPerMember,
      currency: currency,
      balances: balances,
      transactions: transactions,
      tripFundShortfalls: tripFundShortfalls,
    );
  }

  double? _commonContributionTarget(Iterable<double> contributionAmounts) {
    final counts = <double, int>{};
    for (final amount in contributionAmounts) {
      if (amount <= 0) continue;
      final normalizedAmount = double.parse(amount.toStringAsFixed(2));
      counts[normalizedAmount] = (counts[normalizedAmount] ?? 0) + 1;
    }

    if (counts.isEmpty) return null;

    MapEntry<double, int>? best;
    for (final entry in counts.entries) {
      if (entry.value < 2) continue;
      if (best == null ||
          entry.value > best.value ||
          (entry.value == best.value && entry.key > best.key)) {
        best = entry;
      }
    }

    return best?.key;
  }

  List<SettlementTransaction> _settle(List<MemberBalance> balances) {
    if (balances.length < 2) {
      return const [];
    }

    final creditors =
        balances
            .where((balance) => balance.netBalance > 0)
            .map((balance) => balance.copyWith())
            .toList()
          ..sort((a, b) => b.netBalance.compareTo(a.netBalance));

    final debtors =
        balances
            .where((balance) => balance.netBalance < 0)
            .map((balance) => balance.copyWith())
            .toList()
          ..sort((a, b) => a.netBalance.compareTo(b.netBalance));

    final result = <SettlementTransaction>[];
    var creditorIndex = 0;
    var debtorIndex = 0;

    while (creditorIndex < creditors.length && debtorIndex < debtors.length) {
      final creditor = creditors[creditorIndex];
      final debtor = debtors[debtorIndex];
      final payment = min(creditor.netBalance, -debtor.netBalance);

      if (payment <= 0) {
        break;
      }

      result.add(
        SettlementTransaction(
          from: debtor.name,
          to: creditor.name,
          amount: payment,
          currency: currency,
          timestamp: DateTime.now(),
        ),
      );

      creditors[creditorIndex] = creditor.copyWith(
        netBalance: creditor.netBalance - payment,
      );
      debtors[debtorIndex] = debtor.copyWith(
        netBalance: debtor.netBalance + payment,
      );

      if (creditors[creditorIndex].netBalance.abs() < 0.0001) {
        creditorIndex++;
      }
      if (debtors[debtorIndex].netBalance.abs() < 0.0001) {
        debtorIndex++;
      }
    }

    return result;
  }

  List<SettlementTransaction> _tripFundShortfalls(
    List<MemberBalance> balances,
  ) {
    return balances
        .where((balance) => balance.netBalance < -0.0001)
        .map((balance) {
          final shortfall = -balance.netBalance;
          if (shortfall <= 0.0001) return null;
          return SettlementTransaction(
            from: balance.name,
            to: 'Trip fund',
            amount: shortfall,
            currency: currency,
            timestamp: DateTime.now(),
          );
        })
        .whereType<SettlementTransaction>()
        .toList();
  }

  List<SettlementTransaction> _catchUpTransactions(
    List<MemberBalance> balances,
    List<SettlementTransaction> directTransactions,
  ) {
    final paidByMember = <String, double>{};
    for (final transaction in directTransactions) {
      paidByMember[transaction.from] =
          (paidByMember[transaction.from] ?? 0) + transaction.amount;
    }

    final fundedMembers = balances
        .where(
          (balance) =>
              balance.totalShare > 0 &&
              balance.totalContributed >= balance.totalShare - 0.0001,
        )
        .toList();

    if (fundedMembers.isEmpty) {
      return const [];
    }

    final result = <SettlementTransaction>[];
    for (final balance in balances.where(
      (balance) => balance.netBalance < -0.0001,
    )) {
      final remainingShortfall =
          -balance.netBalance - (paidByMember[balance.name] ?? 0);
      if (remainingShortfall <= 0.0001) continue;

      final receivers = fundedMembers
          .where((member) => member.memberId != balance.memberId)
          .toList();
      if (receivers.isEmpty) continue;

      final paymentPerReceiver = remainingShortfall / receivers.length;
      if (paymentPerReceiver <= 0.0001) continue;

      for (final receiver in receivers) {
        result.add(
          SettlementTransaction(
            from: balance.name,
            to: receiver.name,
            amount: paymentPerReceiver,
            currency: currency,
            timestamp: DateTime.now(),
          ),
        );
      }
    }

    return result;
  }
}

class SettlementResult {
  final double totalExpense;
  final double totalContribution;
  final double cashRemaining;
  final double remainingSharePerMember;
  final double sharePerMember;
  final String currency;
  final List<MemberBalance> balances;
  final List<SettlementTransaction> transactions;
  final List<SettlementTransaction> tripFundShortfalls;

  const SettlementResult({
    required this.totalExpense,
    this.totalContribution = 0,
    this.cashRemaining = 0,
    this.remainingSharePerMember = 0,
    required this.sharePerMember,
    required this.currency,
    required this.balances,
    required this.transactions,
    this.tripFundShortfalls = const [],
  });
}
