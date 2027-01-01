import 'package:campus_event_registration_app/services/event_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final workshop = {
    'title': 'Flutter Workshop',
    'category': 'Academic',
    'venue': 'KICT Hall',
    'description': 'Learn Flutter basics.',
    'dateTime': Timestamp.fromDate(DateTime(2027, 1, 15, 9)),
    'registrationDeadline': Timestamp.fromDate(DateTime(2027, 1, 14, 18)),
  };

  test('keeps each ID with its event in date order', () async {
    final service = EventService(
      readDocuments: () async => {
        'event002': {
          ...workshop,
          'title': 'Career Talk',
          'dateTime': Timestamp.fromDate(DateTime(2027, 1, 20)),
        },
        'event001': workshop,
      },
    );
    final events = await service.getEvents();
    expect(events.map((event) => event.id), ['event001', 'event002']);
    expect(events.first.title, 'Flutter Workshop');
    expect(events.first.venue, 'KICT Hall');
  });

  test('empty collection returns an empty list', () async {
    final service = EventService(readDocuments: () async => {});
    expect(await service.getEvents(), isEmpty);
  });

  test('reports a missing title to the caller', () async {
    final invalid = {...workshop}..remove('title');
    final service = EventService(
      readDocuments: () async => {'event001': invalid},
    );
    await expectLater(service.getEvents(), throwsFormatException);
  });

  test('a denied read is different from an empty catalogue', () async {
    final error = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'permission-denied',
    );
    final service = EventService(readDocuments: () async => throw error);
    await expectLater(service.getEvents(), throwsA(same(error)));
  });
}
