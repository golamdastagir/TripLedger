import 'package:tripledger/core/settlement/settlement_engine.dart';
import 'package:tripledger/features/settlement/settlement_state.dart';

class _SettlementCache {
  SettlementResult result;
  DateTime computedAt;
  bool isDirty;

  _SettlementCache({
    required this.result,
    required this.computedAt,
    this.isDirty = false,
  });
}

class SettlementController {
  SettlementState state = SettlementState.initial();

  static final Map<String, _SettlementCache> _cache = {};

  static SettlementResult? getCachedResult(String tripId) {
    final cache = _cache[tripId];
    return cache?.result;
  }

  static bool isDirty(String tripId) {
    return _cache[tripId]?.isDirty ?? true;
  }

  static void markDirty(String tripId) {
    final cache = _cache[tripId];
    if (cache != null) {
      cache.isDirty = true;
    }
  }

  Future<void> loadSettlement(
    String tripId, {
    bool forceRefresh = false,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    final cache = _cache[tripId];
    if (!forceRefresh && cache != null && !cache.isDirty) {
      state = state.copyWith(
        isLoading: false,
        result: cache.result,
        transactions: cache.result.transactions,
      );
      return;
    }

    try {
      final engine = await SettlementEngine.fromTripId(tripId);
      final result = engine.calculate();
      _cache[tripId] = _SettlementCache(
        result: result,
        computedAt: DateTime.now(),
        isDirty: false,
      );

      state = state.copyWith(
        isLoading: false,
        result: result,
        transactions: result.transactions,
      );
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        error: error.toString(),
        result: null,
        transactions: const [],
      );
    }
  }

  Future<void> refresh(String tripId) async {
    await loadSettlement(tripId, forceRefresh: true);
  }
}
