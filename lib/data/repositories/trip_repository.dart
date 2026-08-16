import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/member_model.dart';
import '../models/trip_model.dart';

class TripRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _tripCollection =>
      _firestore.collection('trips');

  DocumentReference<Map<String, dynamic>> tripDoc(String tripId) {
    return _tripCollection.doc(tripId);
  }

  Future<String> createTrip({
    required TripModel trip,
    required List<MemberModel> members,
  }) async {
    final tripRef = _tripCollection.doc();

    await tripRef.set(trip.toMap());

    final batch = _firestore.batch();

    for (final member in members) {
      final memberRef = tripRef.collection('members').doc();
      batch.set(memberRef, {...member.toMap(), 'tripId': tripRef.id});
    }

    await batch.commit();

    return tripRef.id;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchTrips() {
    return _tripCollection.snapshots();
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchTrip(String tripId) {
    return tripDoc(tripId).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchLedger(
    String tripId, {
    String? type,
  }) {
    final ledgerRef = tripDoc(tripId).collection('ledger');
    return type == null
        ? ledgerRef.snapshots()
        : ledgerRef.where('type', isEqualTo: type).snapshots();
  }

  Future<int> getMemberCount(String tripId) async {
    final snapshot = await tripDoc(tripId).collection('members').get();
    return snapshot.docs
        .map((doc) => MemberModel.fromMap(doc.id, doc.data()))
        .where(
          (member) =>
              member.status != TripMemberStatus.inactive &&
              member.status != TripMemberStatus.removed,
        )
        .length;
  }

  Future<List<MemberModel>> getTripMembers(String tripId) async {
    final snapshot = await tripDoc(tripId).collection('members').get();
    return snapshot.docs
        .map((doc) => MemberModel.fromMap(doc.id, doc.data()))
        .where((member) => member.status != TripMemberStatus.removed)
        .toList();
  }

  Future<void> addTripMember(String tripId, MemberModel member) async {
    final memberRef = tripDoc(tripId).collection('members').doc();
    await memberRef.set({...member.toMap(), 'tripId': tripId});
  }

  Future<void> updateTripMember(
    String tripId,
    String memberId,
    Map<String, dynamic> update,
  ) async {
    await tripDoc(tripId).collection('members').doc(memberId).update(update);
  }

  Future<void> deleteTripMember(String tripId, String memberId) async {
    await tripDoc(tripId).collection('members').doc(memberId).delete();
  }

  Future<void> deleteTrip(String tripId) async {
    final tripRef = tripDoc(tripId);
    final batch = _firestore.batch();

    final memberSnapshot = await tripRef.collection('members').get();
    for (final memberDoc in memberSnapshot.docs) {
      batch.delete(memberDoc.reference);
    }

    final ledgerSnapshot = await tripRef.collection('ledger').get();
    for (final ledgerDoc in ledgerSnapshot.docs) {
      batch.delete(ledgerDoc.reference);
    }

    batch.delete(tripRef);
    await batch.commit();
  }
}
