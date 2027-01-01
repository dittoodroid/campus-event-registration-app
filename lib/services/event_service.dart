import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/event.dart';

// Each document ID points to the fields stored in that document.
typedef EventDocuments = Map<String, Map<String, dynamic>>;

class EventService {
  final Future<EventDocuments> Function() _readDocuments;

  // Tests can supply sample documents without connecting to Firebase.
  EventService({Future<EventDocuments> Function()? readDocuments})
    : _readDocuments = readDocuments ?? _readFirestore;

  static Future<EventDocuments> _readFirestore() async {
    final snapshot = await FirebaseFirestore.instance
        .collection('events')
        .get();
    return {for (final doc in snapshot.docs) doc.id: doc.data()};
  }

  /// Fetch all events once, earliest first. Let the screen handle read errors.
  Future<List<Event>> getEvents() async {
    final documents = await _readDocuments();
    final events = <Event>[];
    for (final doc in documents.entries) {
      final event = Event.fromFirestore(doc.key, doc.value);
      events.add(event);
    }

    events.sort((a, b) => a.dateTime.compareTo(b.dateTime));
    return events;
  }
}
