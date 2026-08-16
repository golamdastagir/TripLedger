import 'package:cloud_firestore/cloud_firestore.dart';

class UserProfileModel {
  final String id;
  final String name;
  final String email;
  final String profilePictureUrl;
  final String dateOfBirth;
  final String gender;
  final String bio;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastActiveAt;

  const UserProfileModel({
    required this.id,
    required this.name,
    required this.email,
    required this.profilePictureUrl,
    required this.dateOfBirth,
    required this.gender,
    required this.bio,
    required this.createdAt,
    required this.updatedAt,
    this.lastActiveAt,
  });

  factory UserProfileModel.fromMap(String id, Map<String, dynamic> data) {
    return UserProfileModel(
      id: id,
      name: data['name'] as String? ?? '',
      email: data['email'] as String? ?? '',
      profilePictureUrl:
          data['profilePictureUrl'] as String? ??
          data['photoUrl'] as String? ??
          '',
      dateOfBirth: data['dateOfBirth'] as String? ?? '',
      gender: data['gender'] as String? ?? '',
      bio: data['bio'] as String? ?? '',
      createdAt: _parseDate(data['createdAt']),
      updatedAt: _parseDate(data['updatedAt']),
      lastActiveAt: data['lastActiveAt'] == null
          ? null
          : _parseDate(data['lastActiveAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'uid': id,
      'email': email,
      'emailLower': email.toLowerCase().trim(),
      'profilePictureUrl': profilePictureUrl,
      'photoUrl': profilePictureUrl,
      'dateOfBirth': dateOfBirth,
      'gender': gender,
      'bio': bio,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
      if (lastActiveAt != null)
        'lastActiveAt': Timestamp.fromDate(lastActiveAt!),
    };
  }

  UserProfileModel copyWith({
    String? name,
    String? profilePictureUrl,
    String? dateOfBirth,
    String? gender,
    String? bio,
    DateTime? updatedAt,
    DateTime? lastActiveAt,
  }) {
    return UserProfileModel(
      id: id,
      name: name ?? this.name,
      email: email,
      profilePictureUrl: profilePictureUrl ?? this.profilePictureUrl,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      gender: gender ?? this.gender,
      bio: bio ?? this.bio,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastActiveAt: lastActiveAt ?? this.lastActiveAt,
    );
  }

  static DateTime _parseDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}
