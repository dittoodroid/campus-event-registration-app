import 'package:campus_event_registration_app/models/event.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime(2027, 1, 5, 9);
  final deadline = DateTime(2027, 1, 4, 18);
  final data = {
    'title': 'Flutter Workshop',
    'category': 'Academic',
    'description': 'Build your first app.',
    'venue': 'Computer Lab 1',
    'dateTime': Timestamp.fromDate(start),
    'registrationDeadline': Timestamp.fromDate(deadline),
  };

  test('reads the document ID, event details and both dates', () {
    final event = Event.fromFirestore('workshop01', data);

    expect(event.id, 'workshop01');
    expect(event.title, 'Flutter Workshop');
    expect(event.category, 'Academic');
    expect(event.description, 'Build your first app.');
    expect(event.venue, 'Computer Lab 1');
    expect(event.dateTime, start);
    expect(event.registrationDeadline, deadline);
  });

  test('rejects a missing venue', () {
    final incomplete = {...data}..remove('venue');
    expect(
      () => Event.fromFirestore('workshop01', incomplete),
      throwsFormatException,
    );
  });

  test('rejects dates stored as text', () {
    final invalid = {...data, 'dateTime': '5 January'};
    expect(
      () => Event.fromFirestore('workshop01', invalid),
      throwsFormatException,
    );
  });
}
