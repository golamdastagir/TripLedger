class SettlementTransaction {
  final String from;
  final String to;
  final double amount;
  final String currency;
  final DateTime? timestamp;

  const SettlementTransaction({
    required this.from,
    required this.to,
    required this.amount,
    required this.currency,
    this.timestamp,
  });
}
