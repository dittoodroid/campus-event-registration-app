import 'package:cloud_firestore/cloud_firestore.dart';

import 'event.dart';

/// Persisted lifecycle state for a student's event registration (BR02, BR05).
enum RegistrationStatus {
  active,
  cancelled;

  String get firestoreValue => switch (this) {
    RegistrationStatus.active => 'active',
    RegistrationStatus.cancelled => 'cancelled',
  };

  static RegistrationStatus fromFirestoreValue(Object? value) {
    return switch (value) {
      'active' => RegistrationStatus.active,
      'cancelled' => RegistrationStatus.cancelled,
      _ => throw FormatException('Invalid registration status: $value.'),
    };
  }
}

/// Registration record matching `firestore.rules` and `docs/TASKS.md`.
///
/// Firestore stores exactly five fields under `registrations/{userId_eventId}`:
/// `userId`, `eventId`, `status`, `createdAt`, and `updatedAt`.
/// [event] is populated client-side from `events/{eventId}` for display only.
class Registration {
  final String id;
  final String userId;
  final String eventId;
  final RegistrationStatus status;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final Event? event;

  const Registration({
    required this.id,
    required this.userId,
    required this.eventId,
    required this.status,
    this.createdAt,
    this.updatedAt,
    this.event,
  });

  /// Deterministic document ID enforcing one record per student per event (BR02, BR05).
  static String documentId(String userId, String eventId) =>
      '${userId.trim()}_${eventId.trim()}';

  bool get isActive => status == RegistrationStatus.active;

  factory Registration.fromFirestore(String id, Map<String, dynamic> data) {
    String readRequiredText(String key) {
      final value = data[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      throw FormatException('Registration $id requires text for $key.');
    }

    DateTime? readOptionalDate(String key) {
      if (!data.containsKey(key) || data[key] == null) return null;
      final value = data[key];
      if (value is Timestamp) return value.toDate().toUtc();
      throw FormatException('Registration $id requires a Timestamp for $key.');
    }

    return Registration(
      id: id,
      userId: readRequiredText('userId'),
      eventId: readRequiredText('eventId'),
      status: RegistrationStatus.fromFirestoreValue(data['status']),
      createdAt: readOptionalDate('createdAt'),
      updatedAt: readOptionalDate('updatedAt'),
    );
  }

  /// Return a copy enriched in memory with details from [event].
  Registration withEvent(Event event) {
    return Registration(
      id: id,
      userId: userId,
      eventId: eventId,
      status: status,
      createdAt: createdAt,
      updatedAt: updatedAt,
      event: event,
    );
  }
}
