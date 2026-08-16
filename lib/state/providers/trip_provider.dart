import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/trip_repository.dart';
import '../../features/ledger/ledger_service.dart';
import '../../features/user_mapping/user_trip_service.dart';

final tripRepositoryProvider = Provider<TripRepository>((ref) {
  return TripRepository();
});

final userTripServiceProvider = Provider<UserTripService>((ref) {
  return UserTripService();
});

final ledgerServiceProvider = Provider<LedgerService>((ref) {
  return LedgerService();
});
