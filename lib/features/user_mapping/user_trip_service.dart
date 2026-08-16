import 'package:cloud_firestore/cloud_firestore.dart';

import '../../data/models/trip_model.dart';

class UserTripService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<List<TripModel>> getMyTrips({
    required String uid,
    String? email,
  }) async {
    final normalizedEmail = email?.toLowerCase().trim();
    final tripModels = <String, TripModel>{};

    final ownerTrips = await _firestore
        .collection('trips')
        .where('ownerId', isEqualTo: uid)
        .get();

    for (final doc in ownerTrips.docs) {
      tripModels[doc.id] = TripModel.fromMap(doc.id, doc.data());
    }

    final adminTrips = await _firestore
        .collection('trips')
        .where('adminIds', arrayContains: uid)
        .get();

    for (final doc in adminTrips.docs) {
      tripModels[doc.id] = TripModel.fromMap(doc.id, doc.data());
    }

    if (normalizedEmail != null && normalizedEmail.isNotEmpty) {
      final trips = await _firestore.collection('trips').get();
      for (final tripDoc in trips.docs) {
        if (tripModels.containsKey(tripDoc.id)) continue;

        var memberSnapshot = await tripDoc.reference
            .collection('members')
            .where('userId', isEqualTo: uid)
            .get();

        if (memberSnapshot.docs.isEmpty && normalizedEmail.isNotEmpty) {
          memberSnapshot = await tripDoc.reference
              .collection('members')
              .where('email', isEqualTo: normalizedEmail)
              .get();
        }

        final activeMemberDocs = memberSnapshot.docs.where((doc) {
          final data = doc.data();
          final status = data['status'] as String? ?? 'active';
          final isActive = data['isActive'] as bool? ?? true;
          return isActive && status == 'active';
        }).toList();

        if (activeMemberDocs.isNotEmpty) {
          tripModels[tripDoc.id] = TripModel.fromMap(
            tripDoc.id,
            tripDoc.data(),
          );
        }
      }
    }

    return tripModels.values.toList();
  }
}
