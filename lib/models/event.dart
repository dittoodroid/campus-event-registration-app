import 'package:cloud_firestore/cloud_firestore.dart';

/// One campus event, shared by the list and details screens.
class Event {
  // Firestore stores the document ID separately from its fields.
  final String id;
  final String title;
  final String category;
  final String description;
  final String venue;
  final DateTime dateTime;
  final DateTime registrationDeadline;

  const Event({
    required this.id,
    required this.title,
    required this.category,
    required this.description,
    required this.venue,
    required this.dateTime,
    required this.registrationDeadline,
  });

  /// Convert a Firestore document's fields into values the screens can use.
  factory Event.fromFirestore(String id, Map<String, dynamic> data) {
    String readText(String key) {
      final value = data[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      throw FormatException('Event $id requires text for $key.');
    }

    DateTime readDate(String key) {
      final value = data[key];
      if (value is Timestamp) return value.toDate();
      throw FormatException('Event $id requires a Timestamp for $key.');
    }

    return Event(
      id: id,
      title: readText('title'),
      category: readText('category'),
      description: readText('description'),
      venue: readText('venue'),
      dateTime: readDate('dateTime'),
      registrationDeadline: readDate('registrationDeadline'),
    );
  }
}
