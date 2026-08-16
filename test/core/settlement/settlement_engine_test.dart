import 'package:flutter_test/flutter_test.dart';
import 'package:tripledger/core/models/ledger_entry.dart';
import 'package:tripledger/core/settlement/settlement_engine.dart';

void main() {
  test('settles underfunded shares to members who already paid', () {
    final memberIds = List.generate(9, (index) => 'member-$index');
    final memberNames = {for (final id in memberIds) id: id};
    final entries = <LedgerEntry>[
      LedgerEntry(
        id: 'expense',
        type: LedgerEntryType.expense,
        amount: 22500,
        createdAt: DateTime(2026),
      ),
      for (var index = 0; index < 6; index++)
        LedgerEntry(
          id: 'contribution-$index',
          type: LedgerEntryType.contribution,
          amount: 2500,
          memberId: memberIds[index],
          memberName: memberNames[memberIds[index]],
          createdAt: DateTime(2026),
        ),
      LedgerEntry(
        id: 'contribution-6',
        type: LedgerEntryType.contribution,
        amount: 2000,
        memberId: memberIds[6],
        memberName: memberNames[memberIds[6]],
        createdAt: DateTime(2026),
      ),
    ];

    final result = SettlementEngine.fromRawData(
      currency: 'BDT',
      memberIds: memberIds,
      memberNames: memberNames,
      ledgerEntries: entries,
    ).calculate();

    expect(result.sharePerMember, 2500);
    expect(result.balances[6].netBalance, -500);
    expect(result.balances[7].netBalance, -2500);
    expect(result.balances[8].netBalance, -2500);
    expect(result.transactions, hasLength(18));
    expect(
      result.transactions
          .where((transaction) => transaction.from == 'member-6')
          .map((transaction) => transaction.amount),
      everyElement(closeTo(500 / 6, 0.01)),
    );
    expect(
      result.transactions
          .where((transaction) => transaction.from == 'member-7')
          .map((transaction) => transaction.amount),
      everyElement(closeTo(2500 / 6, 0.01)),
    );
    expect(result.tripFundShortfalls, hasLength(3));
    expect(
      result.tripFundShortfalls.map((transaction) => transaction.from),
      containsAll(['member-6', 'member-7', 'member-8']),
    );
    expect(result.tripFundShortfalls.first.amount, 500);
  });
}
