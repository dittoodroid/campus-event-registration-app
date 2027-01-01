import 'package:campus_event_registration_app/models/event.dart';
import 'package:campus_event_registration_app/models/registration.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final createdAt = DateTime.utc(2027, 1, 2, 8);
  final updatedAt = DateTime.utc(2027, 1, 3, 9);

  final fullData = <String, dynamic>{
    'userId': 'userA',
    'eventId': 'event01',
    'status': 'active',
    'createdAt': Timestamp.fromDate(createdAt),
    'updatedAt': Timestamp.fromDate(updatedAt),
  };

  test('builds deterministic userId_eventId document IDs', () {
    expect(Registration.documentId('userA', 'event01'), 'userA_event01');
    expect(Registration.documentId(' userA ', ' event01 '), 'userA_event01');
  });

  test('parses an active registration document with UTC timestamps', () {
    final reg = Registration.fromFirestore('userA_event01', fullData);

    expect(reg.id, 'userA_event01');
    expect(reg.userId, 'userA');
    expect(reg.eventId, 'event01');
    expect(reg.status, RegistrationStatus.active);
    expect(reg.isActive, isTrue);
    expect(reg.createdAt, createdAt);
    expect(reg.updatedAt, updatedAt);
    expect(reg.event, isNull);
  });

  test('parses a cancelled registration document', () {
    final reg = Registration.fromFirestore('userA_event01', {
      ...fullData,
      'status': 'cancelled',
    });

    expect(reg.status, RegistrationStatus.cancelled);
    expect(reg.isActive, isFalse);
    expect(reg.createdAt, createdAt);
    expect(reg.updatedAt, updatedAt);
  });

  test('supports minimal documents and enriches details with withEvent', () {
    final reg = Registration.fromFirestore('userA_event01', {
      'userId': 'userA',
      'eventId': 'event01',
      'status': 'active',
    });

    expect(reg.createdAt, isNull);
    expect(reg.updatedAt, isNull);

    final event = Event(
      id: 'event01',
      title: 'Flutter Workshop',
      category: 'Academic',
      description: 'Hands-on session.',
      venue: 'KICT Hall',
      dateTime: DateTime.utc(2027, 1, 15, 1),
      registrationDeadline: DateTime.utc(2027, 1, 14, 10),
    );
    final enriched = reg.withEvent(event);

    expect(enriched.id, 'userA_event01');
    expect(enriched.event, same(event));
  });

  test('rejects missing required fields and invalid values', () {
    final missingUser = {...fullData}..remove('userId');
    final missingEvent = {...fullData}..remove('eventId');
    final badStatus = {...fullData, 'status': 'pending'};
    final badCreated = {...fullData, 'createdAt': '2027-01-02'};
    final badUpdated = {...fullData, 'updatedAt': 12345};

    expect(
      () => Registration.fromFirestore('id1', missingUser),
      throwsFormatException,
    );
    expect(
      () => Registration.fromFirestore('id1', missingEvent),
      throwsFormatException,
    );
    expect(
      () => Registration.fromFirestore('id1', badStatus),
      throwsFormatException,
    );
    expect(
      () => Registration.fromFirestore('id1', badCreated),
      throwsFormatException,
    );
    expect(
      () => Registration.fromFirestore('id1', badUpdated),
      throwsFormatException,
    );
  });
}
