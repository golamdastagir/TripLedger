import 'package:flutter/material.dart';
import 'package:tripledger/core/models/settlement_transaction.dart';
import 'package:tripledger/features/settlement/settlement_controller.dart';

class SettlementScreen extends StatefulWidget {
  final String tripId;
  final String tripName;

  const SettlementScreen({
    super.key,
    required this.tripId,
    required this.tripName,
  });

  @override
  State<SettlementScreen> createState() => _SettlementScreenState();
}

class _SettlementScreenState extends State<SettlementScreen> {
  final SettlementController _controller = SettlementController();

  @override
  void initState() {
    super.initState();
    _loadSettlement();
  }

  Future<void> _loadSettlement() async {
    final loadFuture = _controller.loadSettlement(
      widget.tripId,
      forceRefresh: true,
    );
    setState(() {});
    await loadFuture;
    if (!mounted) return;
    setState(() {});
  }

  String currencySymbol(String code) {
    const symbols = {
      'USD': '\$',
      'EUR': '€',
      'GBP': '£',
      'BDT': '৳',
      'INR': '₹',
      'JPY': '¥',
    };
    return symbols[code] ?? code;
  }

  String formatMoney(double amount, String currencyCode) {
    final symbol = currencySymbol(currencyCode);
    return '$symbol ${amount.toStringAsFixed(2)}';
  }

  List<_SettlementGroup> _groupTransactions(
    List<SettlementTransaction> transactions,
  ) {
    final usedIndexes = <int>{};
    final groups = <_SettlementGroup>[];
    final byPayerAndAmount = <String, List<int>>{};

    for (var index = 0; index < transactions.length; index++) {
      final tx = transactions[index];
      byPayerAndAmount
          .putIfAbsent('${tx.from}|${_amountKey(tx.amount)}', () => [])
          .add(index);
    }

    for (final indexes in byPayerAndAmount.values) {
      if (indexes.length < 2) continue;
      final first = transactions[indexes.first];
      groups.add(
        _SettlementGroup(
          firstIndex: indexes.first,
          payers: [first.from],
          receivers: indexes.map((index) => transactions[index].to).toList(),
          amount: first.amount,
          currency: first.currency,
        ),
      );
      usedIndexes.addAll(indexes);
    }

    final byReceiverAndAmount = <String, List<int>>{};
    for (var index = 0; index < transactions.length; index++) {
      if (usedIndexes.contains(index)) continue;
      final tx = transactions[index];
      byReceiverAndAmount
          .putIfAbsent('${tx.to}|${_amountKey(tx.amount)}', () => [])
          .add(index);
    }

    for (final indexes in byReceiverAndAmount.values) {
      if (indexes.length < 2) continue;
      final first = transactions[indexes.first];
      groups.add(
        _SettlementGroup(
          firstIndex: indexes.first,
          payers: indexes.map((index) => transactions[index].from).toList(),
          receivers: [first.to],
          amount: first.amount,
          currency: first.currency,
        ),
      );
      usedIndexes.addAll(indexes);
    }

    for (var index = 0; index < transactions.length; index++) {
      if (usedIndexes.contains(index)) continue;
      final tx = transactions[index];
      groups.add(
        _SettlementGroup(
          firstIndex: index,
          payers: [tx.from],
          receivers: [tx.to],
          amount: tx.amount,
          currency: tx.currency,
        ),
      );
    }

    groups.sort((a, b) => a.firstIndex.compareTo(b.firstIndex));
    return groups;
  }

  int _amountKey(double amount) => (amount * 100).round();

  @override
  Widget build(BuildContext context) {
    final state = _controller.state;
    final result = state.result;
    final currencyCode = result?.currency ?? 'USD';
    final transactions = state.transactions;
    final transactionGroups = _groupTransactions(transactions);
    final tripFundShortfalls = result?.tripFundShortfalls ?? const [];
    final hasTripFundShortfalls = tripFundShortfalls.isNotEmpty;
    final totalDebtResolved = transactions.fold<double>(
      0.0,
      (sum, tx) => sum + tx.amount,
    );
    final memberCount = result?.balances.length ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Settle Up')),
      body: RefreshIndicator(
        onRefresh: _loadSettlement,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Text(
                widget.tripName,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              const Text(
                'Settlement Summary',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              if (result != null) ...[
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Trip fund status',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Cash remaining: ${formatMoney(result.cashRemaining, currencyCode)}',
                        ),
                        const SizedBox(height: 4),
                        Text(
                          result.cashRemaining >= 0
                              ? 'Each member receives: ${formatMoney(result.remainingSharePerMember, currencyCode)}'
                              : 'Still needed per member: ${formatMoney(result.remainingSharePerMember.abs(), currencyCode)}',
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Person-to-person settlement below stays focused on members only.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (tripFundShortfalls.isNotEmpty) ...[
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Underpaid trip fund',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'These members are below the expected contribution. The final settlement asks them to catch up with members who already paid.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 10),
                          ...tripFundShortfalls.map(
                            (shortfall) => Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Row(
                                children: [
                                  Expanded(child: Text(shortfall.from)),
                                  Text(
                                    formatMoney(shortfall.amount, currencyCode),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ],
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hasTripFundShortfalls
                                  ? 'Person-to-person resolved'
                                  : 'Debt resolved',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(formatMoney(totalDebtResolved, currencyCode)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '$memberCount members',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text('${transactionGroups.length} settlements'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (state.isLoading)
                const Center(child: CircularProgressIndicator())
              else if (state.error != null)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Error: ${state.error}'),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _loadSettlement,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              else if (transactions.isEmpty)
                Center(
                  child: Text(
                    hasTripFundShortfalls
                        ? 'No person-to-person settlement required'
                        : 'No settlement required',
                  ),
                )
              else
                ListView.separated(
                  physics: const NeverScrollableScrollPhysics(),
                  shrinkWrap: true,
                  itemCount: transactionGroups.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final group = transactionGroups[index];
                    final scheme = Theme.of(context).colorScheme;
                    return Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: scheme.surfaceContainerHighest,
                              child: Icon(
                                Icons.payments_outlined,
                                color: scheme.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    group.payersText,
                                    softWrap: true,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.arrow_downward,
                                        size: 18,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        group.payVerb,
                                        style: TextStyle(
                                          color: scheme.onSurfaceVariant,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    group.receiversText,
                                    softWrap: true,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    group.description,
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${formatMoney(group.amount, currencyCode)}${group.isGrouped ? ' each' : ''}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettlementGroup {
  final int firstIndex;
  final List<String> payers;
  final List<String> receivers;
  final double amount;
  final String currency;

  const _SettlementGroup({
    required this.firstIndex,
    required this.payers,
    required this.receivers,
    required this.amount,
    required this.currency,
  });

  bool get isGrouped => payers.length > 1 || receivers.length > 1;
  String get payersText => payers.join(', ');
  String get receiversText => receivers.join(', ');
  String get payVerb => payers.length > 1 ? 'pay' : 'pays';

  String get description {
    if (payers.length > 1 && receivers.length == 1) {
      return 'Recommended transfer from each person';
    }
    if (receivers.length > 1 && payers.length == 1) {
      return 'Recommended transfer to each person';
    }
    return 'Recommended transfer';
  }
}
