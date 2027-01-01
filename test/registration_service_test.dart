import 'package:campus_event_registration_app/models/event.dart';
import 'package:campus_event_registration_app/services/registration_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

const _serverTimeSentinel = Object();
const _createFields = {'userId', 'eventId', 'status', 'createdAt', 'updatedAt'};
const _updateFields = {'status', 'updatedAt'};

class _RulesFakeTransaction implements RegistrationTransaction {
  final _RulesFakeBackend backend;
  final List<void Function()> _pendingWrites = [];
  bool _wrote = false;

  _RulesFakeTransaction(this.backend);

  @override
  Future<Map<String, dynamic>?> getEvent(String eventId) async {
    if (_wrote) throw StateError('Transaction read occurred after write.');
    final doc = backend.events[eventId];
    return doc == null ? null : Map<String, dynamic>.from(doc);
  }

  @override
  Future<Map<String, dynamic>?> getRegistration(String registrationId) async {
    if (_wrote) throw StateError('Transaction read occurred after write.');
    final doc = backend.registrations[registrationId];
    return doc == null ? null : Map<String, dynamic>.from(doc);
  }

  @override
  void createRegistration(String registrationId, Map<String, dynamic> data) {
    _wrote = true;
    // Enforce firestore.rules `allow create` contract exactly.
    expect(data.keys.toSet(), _createFields);
    expect(registrationId, '${data['userId']}_${data['eventId']}');
    expect(data['status'], 'active');
    expect(identical(data['createdAt'], _serverTimeSentinel), isTrue);
    expect(identical(data['updatedAt'], _serverTimeSentinel), isTrue);

    final copy = backend._materialize(data);
    _pendingWrites.add(() {
      backend.createCount++;
      backend.registrations[registrationId] = copy;
    });
  }

  @override
  void updateRegistration(String registrationId, Map<String, dynamic> data) {
    _wrote = true;
    // Enforce firestore.rules `allow update` contract exactly.
    expect(data.keys.toSet().difference(_updateFields), isEmpty);
    expect(data.keys.toSet(), _updateFields);
    expect(identical(data['updatedAt'], _serverTimeSentinel), isTrue);

    final copy = backend._materialize(data);
    _pendingWrites.add(() {
      backend.updateCount++;
      final existing = backend.registrations[registrationId];
      if (existing == null) {
        throw FirebaseException(plugin: 'cloud_firestore', code: 'not-found');
      }
      final prevStatus = existing['status'];
      final nextStatus = copy['status'];
      final validTransition =
          (prevStatus == 'active' && nextStatus == 'cancelled') ||
          (prevStatus == 'cancelled' && nextStatus == 'active');
      expect(
        validTransition,
        isTrue,
        reason: 'Invalid status transition $prevStatus -> $nextStatus',
      );
      backend.registrations[registrationId] = {...existing, ...copy};
    });
  }

  void commit() {
    for (final write in _pendingWrites) {
      write();
    }
  }
}

class _RulesFakeBackend implements RegistrationBackend {
  final Map<String, Map<String, dynamic>> events;
  final Map<String, Map<String, dynamic>> registrations = {};
  DateTime serverNow;
  FirebaseException? transactionError;
  FirebaseException? readError;
  int createCount = 0;
  int updateCount = 0;

  _RulesFakeBackend({required this.events, required this.serverNow});

  Map<String, dynamic> _materialize(Map<String, dynamic> data) {
    return {
      for (final entry in data.entries)
        entry.key: identical(entry.value, _serverTimeSentinel)
            ? Timestamp.fromDate(serverNow.toUtc())
            : entry.value,
    };
  }

  @override
  Object serverTimestamp() => _serverTimeSentinel;

  @override
  Future<T> runTransaction<T>(
    Future<T> Function(RegistrationTransaction tx) action,
  ) async {
    if (transactionError != null) throw transactionError!;
    final tx = _RulesFakeTransaction(this);
    final result = await action(tx);
    tx.commit();
    return result;
  }

  @override
  Future<Map<String, Map<String, dynamic>>> getRegistrationsForUser(
    String userId,
  ) async {
    if (readError != null) throw readError!;
    return {
      for (final entry in registrations.entries)
        if (entry.value['userId'] == userId)
          entry.key: Map<String, dynamic>.from(entry.value),
    };
  }

  @override
  Future<Map<String, dynamic>?> getRegistrationById(
    String registrationId,
  ) async {
    if (readError != null) throw readError!;
    final doc = registrations[registrationId];
    return doc == null ? null : Map<String, dynamic>.from(doc);
  }
}

void main() {
  final baseNow = DateTime.utc(2027, 1, 1, 9);
  final openDeadline = DateTime.utc(2027, 1, 14, 10);
  final closedDeadline = DateTime.utc(2026, 12, 27, 10);

  Event buildEvent({
    String id = 'event01',
    String title = 'Flutter Workshop',
    DateTime? dateTime,
    DateTime? deadline,
  }) {
    return Event(
      id: id,
      title: title,
      category: 'Academic',
      description: 'Learn Flutter basics.',
      venue: 'KICT Hall',
      dateTime: dateTime ?? DateTime.utc(2027, 1, 15, 1),
      registrationDeadline: deadline ?? openDeadline,
    );
  }

  Map<String, dynamic> eventDoc(Event event) => {
    'title': event.title,
    'category': event.category,
    'description': event.description,
    'venue': event.venue,
    'dateTime': Timestamp.fromDate(event.dateTime.toUtc()),
    'registrationDeadline': Timestamp.fromDate(
      event.registrationDeadline.toUtc(),
    ),
  };

  test('BR01 rejects missing userId on register, list and cancel', () async {
    final openEvent = buildEvent();
    final backend = _RulesFakeBackend(
      events: {openEvent.id: eventDoc(openEvent)},
      serverNow: baseNow,
    );
    final service = RegistrationService(backend: backend, now: () => baseNow);
    final changesBefore = RegistrationService.changes.value;

    await expectLater(
      service.registerForEvent(userId: null, event: openEvent),
      throwsA(
        isA<RegistrationException>().having(
          (e) => e.code,
          'code',
          RegistrationErrorCode.unauthenticated,
        ),
      ),
    );
    await expectLater(
      service.getUserRegistrations('   '),
      throwsA(
        isA<RegistrationException>().having(
          (e) => e.code,
          'code',
          RegistrationErrorCode.unauthenticated,
        ),
      ),
    );
    await expectLater(
      service.cancelRegistration(userId: '', eventId: openEvent.id),
      throwsA(
        isA<RegistrationException>().having(
          (e) => e.code,
          'code',
          RegistrationErrorCode.unauthenticated,
        ),
      ),
    );
    expect(
      await service.isRegistered(userId: null, eventId: openEvent.id),
      isFalse,
    );
    expect(RegistrationService.changes.value, changesBefore);
  });

  test('BR02 creates exact 5-field doc once and rejects duplicates', () async {
    final openEvent = buildEvent();
    final backend = _RulesFakeBackend(
      events: {openEvent.id: eventDoc(openEvent)},
      serverNow: baseNow,
    );
    final service = RegistrationService(backend: backend, now: () => baseNow);
    final changesBefore = RegistrationService.changes.value;

    final first = await service.registerForEvent(
      userId: 'userA',
      event: openEvent,
    );
    expect(first.id, 'userA_event01');
    expect(first.isActive, isTrue);
    expect(first.event?.title, 'Flutter Workshop');
    expect(backend.registrations['userA_event01']?.keys.toSet(), _createFields);
    expect(backend.createCount, 1);
    expect(backend.updateCount, 0);
    expect(RegistrationService.changes.value, changesBefore + 1);
    expect(
      await service.isRegistered(userId: 'userA', eventId: openEvent.id),
      isTrue,
    );

    await expectLater(
      service.registerForEvent(userId: 'userA', event: openEvent),
      throwsA(
        isA<RegistrationException>()
            .having((e) => e.code, 'code', RegistrationErrorCode.alreadyRegistered)
            .having((e) => e.message, 'message', 'You are already registered'),
      ),
    );
    expect(backend.registrations.length, 1);
    expect(backend.createCount, 1);
    expect(RegistrationService.changes.value, changesBefore + 1);
  });

  test('BR03 rejects registrations at or after the Firestore deadline', () async {
    final closedEvent = buildEvent(id: 'expired01', deadline: closedDeadline);
    final backend = _RulesFakeBackend(
      events: {closedEvent.id: eventDoc(closedEvent)},
      serverNow: baseNow,
    );
    final staleFutureEvent = buildEvent(
      id: 'expired01',
      deadline: DateTime.utc(2027, 2, 1),
    );
    final service = RegistrationService(backend: backend, now: () => baseNow);
    final changesBefore = RegistrationService.changes.value;

    await expectLater(
      service.registerForEvent(userId: 'userA', event: staleFutureEvent),
      throwsA(
        isA<RegistrationException>()
            .having((e) => e.code, 'code', RegistrationErrorCode.registrationClosed)
            .having((e) => e.message, 'message', 'Registration closed'),
      ),
    );
    expect(backend.registrations, isEmpty);

    final exactDeadlineService = RegistrationService(
      backend: backend,
      now: () => closedDeadline,
    );
    await expectLater(
      exactDeadlineService.registerForEvent(userId: 'userA', event: closedEvent),
      throwsA(
        isA<RegistrationException>().having(
          (e) => e.code,
          'code',
          RegistrationErrorCode.registrationClosed,
        ),
      ),
    );
    expect(backend.registrations, isEmpty);
    expect(RegistrationService.changes.value, changesBefore);
  });

  test('BR03 maps server permission-denied to closed registration error', () async {
    final openEvent = buildEvent();
    final backend = _RulesFakeBackend(
      events: {openEvent.id: eventDoc(openEvent)},
      serverNow: baseNow,
    )..transactionError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    final service = RegistrationService(backend: backend, now: () => baseNow);

    await expectLater(
      service.registerForEvent(userId: 'userA', event: openEvent),
      throwsA(
        isA<RegistrationException>()
            .having((e) => e.code, 'code', RegistrationErrorCode.registrationClosed)
            .having((e) => e.message, 'message', 'Registration closed'),
      ),
    );
  });

  test('handles missing and invalid event documents cleanly', () async {
    final missingEvent = buildEvent(id: 'missing01');
    final invalidEvent = buildEvent(id: 'invalid01');
    final backend = _RulesFakeBackend(
      events: {
        invalidEvent.id: {'title': 'Broken'},
      },
      serverNow: baseNow,
    );
    final service = RegistrationService(backend: backend, now: () => baseNow);

    await expectLater(
      service.registerForEvent(userId: 'userA', event: missingEvent),
      throwsA(
        isA<RegistrationException>().having(
          (e) => e.code,
          'code',
          RegistrationErrorCode.eventNotFound,
        ),
      ),
    );
    await expectLater(
      service.registerForEvent(userId: 'userA', event: invalidEvent),
      throwsA(
        isA<RegistrationException>().having(
          (e) => e.code,
          'code',
          RegistrationErrorCode.invalidData,
        ),
      ),
    );
  });

  test('BR04 isolates user registrations and blocks cross-user cancel', () async {
    final event1 = buildEvent(id: 'event01', title: 'Talk 1');
    final event2 = buildEvent(id: 'event02', title: 'Talk 2');
    final backend = _RulesFakeBackend(
      events: {event1.id: eventDoc(event1), event2.id: eventDoc(event2)},
      serverNow: baseNow,
    );
    final service = RegistrationService(backend: backend, now: () => baseNow);

    await service.registerForEvent(userId: 'userA', event: event1);
    backend.serverNow = baseNow.add(const Duration(minutes: 5));
    await service.registerForEvent(userId: 'userA', event: event2);
    await service.registerForEvent(userId: 'userB', event: event1);

    final userAList = await service.getUserRegistrations('userA');
    expect(userAList.map((r) => r.eventId), ['event02', 'event01']);

    final userBList = await service.getUserRegistrations('userB');
    expect(userBList.map((r) => r.id), ['userB_event01']);

    backend.registrations['userA_spoofed'] = {
      'userId': 'userB',
      'eventId': 'spoofed',
      'status': 'active',
    };
    await expectLater(
      service.cancelRegistration(userId: 'userA', eventId: 'spoofed'),
      throwsA(
        isA<RegistrationException>().having(
          (e) => e.code,
          'code',
          RegistrationErrorCode.permissionDenied,
        ),
      ),
    );
  });

  test('BR05 soft-cancels and reactivates updating only status/updatedAt', () async {
    var currentNow = baseNow;
    final openEvent = buildEvent();
    final backend = _RulesFakeBackend(
      events: {openEvent.id: eventDoc(openEvent)},
      serverNow: currentNow,
    );
    final service = RegistrationService(
      backend: backend,
      now: () => currentNow,
    );

    await service.registerForEvent(userId: 'userA', event: openEvent);
    final originalCreatedAt = backend.registrations['userA_event01']?['createdAt'];

    currentNow = baseNow.add(const Duration(minutes: 10));
    backend.serverNow = currentNow;
    final changesBeforeCancel = RegistrationService.changes.value;
    await service.cancelRegistration(userId: 'userA', eventId: openEvent.id);

    expect(RegistrationService.changes.value, changesBeforeCancel + 1);
    expect(backend.registrations['userA_event01']?['status'], 'cancelled');
    expect(
      backend.registrations['userA_event01']?['createdAt'],
      originalCreatedAt,
    );
    expect(
      backend.registrations['userA_event01']?['updatedAt'],
      Timestamp.fromDate(currentNow),
    );
    expect(await service.getUserRegistrations('userA'), isEmpty);
    expect(
      await service.isRegistered(userId: 'userA', eventId: openEvent.id),
      isFalse,
    );

    // Re-registering before deadline reactivates the existing doc.
    currentNow = baseNow.add(const Duration(minutes: 20));
    backend.serverNow = currentNow;
    final reactivated = await service.registerForEvent(
      userId: 'userA',
      event: openEvent,
    );
    expect(reactivated.id, 'userA_event01');
    expect(reactivated.createdAt, baseNow);
    expect(backend.registrations.length, 1);
    expect(backend.createCount, 1);
    expect(backend.updateCount, 2);
    expect(backend.registrations['userA_event01']?['status'], 'active');
    expect(
      backend.registrations['userA_event01']?['createdAt'],
      originalCreatedAt,
    );

    // Cancel again and verify reactivation after deadline is rejected.
    await service.cancelRegistration(userId: 'userA', eventId: openEvent.id);
    currentNow = openDeadline.add(const Duration(minutes: 1));
    backend.serverNow = currentNow;
    await expectLater(
      service.registerForEvent(userId: 'userA', event: openEvent),
      throwsA(
        isA<RegistrationException>()
            .having((e) => e.code, 'code', RegistrationErrorCode.registrationClosed)
            .having((e) => e.message, 'message', 'Registration closed'),
      ),
    );
    expect(backend.registrations['userA_event01']?['status'], 'cancelled');
  });

  test('maps network failures on register, list and cancel cleanly', () async {
    final openEvent = buildEvent();
    final backend = _RulesFakeBackend(
      events: {openEvent.id: eventDoc(openEvent)},
      serverNow: baseNow,
    );
    final service = RegistrationService(backend: backend, now: () => baseNow);

    backend.transactionError = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
    );
    await expectLater(
      service.registerForEvent(userId: 'userA', event: openEvent),
      throwsA(
        isA<RegistrationException>().having(
          (e) => e.code,
          'code',
          RegistrationErrorCode.networkError,
        ),
      ),
    );

    backend.readError = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
    );
    await expectLater(
      service.getUserRegistrations('userA'),
      throwsA(
        isA<RegistrationException>().having(
          (e) => e.code,
          'code',
          RegistrationErrorCode.networkError,
        ),
      ),
    );

    await expectLater(
      service.cancelRegistration(userId: 'userA', eventId: openEvent.id),
      throwsA(
        isA<RegistrationException>().having(
          (e) => e.code,
          'code',
          RegistrationErrorCode.networkError,
        ),
      ),
    );
  });
}
