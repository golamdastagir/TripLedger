import 'package:cloud_firestore/cloud_firestore.dart';

enum TripStatus { draft, active, completed, archived }

class TripModel {
  final String id;
  final String name;
  final String description;
  final String destination;
  final double? destinationLatitude;
  final double? destinationLongitude;

  final DateTime startDate;
  final DateTime endDate;

  final String currency;
  final double budget;

  final String ownerId;
  final List<String> adminIds;

  final double totalContributions;
  final double totalExpenses;

  final TripStatus status;

  final DateTime createdAt;

  const TripModel({
    required this.id,
    required this.name,
    required this.description,
    required this.destination,
    this.destinationLatitude,
    this.destinationLongitude,
    required this.startDate,
    required this.endDate,
    required this.currency,
    required this.budget,
    required this.ownerId,
    required this.adminIds,
    required this.totalContributions,
    required this.totalExpenses,
    required this.status,
    required this.createdAt,
  });

  factory TripModel.fromMap(String id, Map<String, dynamic> data) {
    return TripModel(
      id: id,
      name: data['name'] ?? '',
      description: data['description'] ?? '',
      destination: data['destination'] ?? '',
      destinationLatitude: (data['destinationLatitude'] as num?)?.toDouble(),
      destinationLongitude: (data['destinationLongitude'] as num?)?.toDouble(),
      startDate: (data['startDate'] as Timestamp).toDate(),
      endDate: (data['endDate'] as Timestamp).toDate(),
      currency: data['baseCurrency'] ?? data['currency'] ?? 'USD',
      budget: (data['budget'] ?? 0).toDouble(),
      ownerId: data['ownerId'] ?? '',
      adminIds:
          ((data['adminIds'] as List<dynamic>?)?.cast<String>() ??
                  [data['ownerId'] ?? ''])
              .toList(),
      totalContributions:
          (data['totalContributions'] ?? data['totalDeposits'] ?? 0).toDouble(),
      totalExpenses: (data['totalExpenses'] ?? 0).toDouble(),
      status: TripStatus.values.firstWhere(
        (e) => e.name == (data['status'] ?? TripStatus.draft.name),
        orElse: () => TripStatus.draft,
      ),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'description': description,
      'destination': destination,
      if (destinationLatitude != null)
        'destinationLatitude': destinationLatitude,
      if (destinationLongitude != null)
        'destinationLongitude': destinationLongitude,
      'startDate': Timestamp.fromDate(startDate),
      'endDate': Timestamp.fromDate(endDate),
      'currency': currency,
      'baseCurrency': currency,
      'budget': budget,
      'ownerId': ownerId,
      'adminIds': adminIds,
      'totalContributions': totalContributions,
      'totalExpenses': totalExpenses,
      'status': status.name,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
