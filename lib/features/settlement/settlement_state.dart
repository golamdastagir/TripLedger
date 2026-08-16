import 'package:tripledger/core/models/settlement_transaction.dart';
import 'package:tripledger/core/settlement/settlement_engine.dart';

class SettlementState {
  final bool isLoading;
  final String? error;
  final SettlementResult? result;
  final List<SettlementTransaction> transactions;

  const SettlementState({
    required this.isLoading,
    this.error,
    this.result,
    required this.transactions,
  });

  factory SettlementState.initial() {
    return const SettlementState(
      isLoading: false,
      error: null,
      result: null,
      transactions: [],
    );
  }

  SettlementState copyWith({
    bool? isLoading,
    String? error,
    SettlementResult? result,
    List<SettlementTransaction>? transactions,
  }) {
    return SettlementState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      result: result ?? this.result,
      transactions: transactions ?? this.transactions,
    );
  }
}
