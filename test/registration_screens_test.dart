import 'dart:async';

import 'package:campus_event_registration_app/models/event.dart';
import 'package:campus_event_registration_app/screens/event_details_screen.dart';
import 'package:campus_event_registration_app/screens/my_registrations_screen.dart';
import 'package:campus_event_registration_app/services/event_service.dart';
import 'package:campus_event_registration_app/services/registration_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _serverTimeSentinel = Object();
const _createFields = {'userId', 'eventId', 'status', 'createdAt', 'updatedAt'};
const _updateFields = {'status', 'updatedAt'};

class _WidgetFakeTx implements RegistrationTransaction {
  final _WidgetFakeBackend backend;
  final List<void Function()> _writes = [];

  _WidgetFakeTx(this.backend);

  @override
  Future<Map<String, dynamic>?> getEvent(String eventId) async {
    final doc = backend.events[eventId];
    return doc == null ? null : Map<String, dynamic>.from(doc);
  }

  @override
  Future<Map<String, dynamic>?> getRegistration(String registrationId) async {
    final doc = backend.registrations[registrationId];
    return doc == null ? null : Map<String, dynamic>.from(doc);
  }

  @override
  void createRegistration(String registrationId, Map<String, dynamic> data) {
    expect(data.keys.toSet(), _createFields);
    final copy = backend._materialize(data);
    _writes.add(() => backend.registrations[registrationId] = copy);
  }

  @override
  void updateRegistration(String registrationId, Map<String, dynamic> data) {
    expect(data.keys.toSet(), _updateFields);
    final copy = backend._materialize(data);
    _writes.add(() {
      final existing = backend.registrations[registrationId]!;
      backend.registrations[registrationId] = {...existing, ...copy};
    });
  }

  void commit() {
    for (final write in _writes) {
      write();
    }
  }
}

class _WidgetFakeBackend implements RegistrationBackend {
  final Map<String, Map<String, dynamic>> events;
  final Map<String, Map<String, dynamic>> registrations = {};
  final DateTime serverNow;
  Completer<void>? transactionGate;
  Completer<void>? readGate;
  FirebaseException? transactionError;
  FirebaseException? readError;

  _WidgetFakeBackend({required this.events, required this.serverNow});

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
    if (transactionGate != null) {
      await transactionGate!.future;
    }
    if (transactionError != null) throw transactionError!;
    final tx = _WidgetFakeTx(this);
    final result = await action(tx);
    tx.commit();
    return result;
  }

  @override
  Future<Map<String, Map<String, dynamic>>> getRegistrationsForUser(
    String userId,
  ) async {
    if (readGate != null) {
      await readGate!.future;
    }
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

/// Mirrors `HomeScreen`'s `IndexedStack` structure with injectable test doubles
/// without altering `lib/screens/home_screen.dart`.
class _TestTabs extends StatefulWidget {
  const _TestTabs({
    required this.eventService,
    required this.registrationService,
    required this.userId,
  });

  final EventService eventService;
  final RegistrationService registrationService;
  final String userId;

  @override
  State<_TestTabs> createState() => _TestTabsState();
}

class _TestEventList extends StatefulWidget {
  const _TestEventList({
    required this.eventService,
    required this.registrationService,
    required this.userId,
  });

  final EventService eventService;
  final RegistrationService registrationService;
  final String userId;

  @override
  State<_TestEventList> createState() => _TestEventListState();
}

class _TestEventListState extends State<_TestEventList> {
  late final Future<List<Event>> _eventsFuture = widget.eventService.getEvents();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Campus Events')),
      body: FutureBuilder<List<Event>>(
        future: _eventsFuture,
        builder: (context, snapshot) {
          final events = snapshot.data;
          if (events == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView.builder(
            itemCount: events.length,
            itemBuilder: (context, index) {
              final event = events[index];
              return Card(
                child: InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (context) => EventDetailsScreen(
                          event: event,
                          registrationService: widget.registrationService,
                          userIdProvider: () => widget.userId,
                        ),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(event.title),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _TestTabsState extends State<_TestTabs> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          _TestEventList(
            eventService: widget.eventService,
            registrationService: widget.registrationService,
            userId: widget.userId,
          ),
          MyRegistrationsScreen(
            registrationService: widget.registrationService,
            eventService: widget.eventService,
            userIdProvider: () => widget.userId,
          ),
          const Scaffold(body: Center(child: Text('Profile'))),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.event), label: 'Events'),
          NavigationDestination(
            icon: Icon(Icons.bookmark_outline),
            label: 'My Registrations',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

void main() {
  final now = DateTime.utc(2027, 1, 1, 9);
  final eventDocuments = <String, Map<String, dynamic>>{
    'open01': {
      'title': 'Flutter Workshop',
      'category': 'Academic',
      'description': 'Hands-on Flutter and Firebase workshop.',
      'venue': 'KICT Hall',
      'dateTime': Timestamp.fromDate(DateTime.utc(2027, 1, 15, 1)),
      'registrationDeadline': Timestamp.fromDate(DateTime.utc(2027, 1, 14, 10)),
    },
    'expired01': {
      'title': 'Past Showcase',
      'category': 'Career',
      'description': 'Already closed event.',
      'venue': 'MPH Hall',
      'dateTime': Timestamp.fromDate(DateTime.utc(2026, 12, 28, 2)),
      'registrationDeadline': Timestamp.fromDate(
        DateTime.utc(2026, 12, 27, 10),
      ),
    },
  };

  EventService buildEventService() =>
      EventService(readDocuments: () async => eventDocuments);

  testWidgets('FR06 TC03/TC04/TC05 end-to-end registration flow in 2 taps', (
    tester,
  ) async {
    final backend = _WidgetFakeBackend(events: eventDocuments, serverNow: now);
    final regService = RegistrationService(backend: backend, now: () => now);

    await tester.pumpWidget(
      MaterialApp(
        home: _TestTabs(
          eventService: buildEventService(),
          registrationService: regService,
          userId: 'userA',
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap 1: open event details.
    await tester.tap(find.text('Flutter Workshop'));
    await tester.pumpAndSettle();

    // Hold transaction to verify loading feedback.
    backend.transactionGate = Completer<void>();
    final registerBtn = find.widgetWithText(FilledButton, 'Register');
    await tester.ensureVisible(registerBtn);
    await tester.pumpAndSettle();

    // Tap 2: register.
    await tester.tap(registerBtn);
    await tester.pump();
    expect(find.text('Registering...'), findsOneWidget);

    backend.transactionGate!.complete();
    backend.transactionGate = null;
    await tester.pumpAndSettle();

    expect(
      find.text('Successfully registered for Flutter Workshop.'),
      findsWidgets,
    );
    expect(find.text('You are registered for this event.'), findsOneWidget);
    expect(backend.registrations['userA_open01']?.keys.toSet(), _createFields);

    // TC04: let the SnackBar dismiss, then tap Register again to verify
    // database-level duplicate rejection.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.ensureVisible(registerBtn);
    await tester.pumpAndSettle();
    await tester.tap(registerBtn);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('You are already registered'),
      ),
      findsOneWidget,
    );
    expect(backend.registrations.length, 1);

    // Back to Events and try expired event (TC05).
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    final pastShowcase = find.text('Past Showcase');
    await tester.scrollUntilVisible(pastShowcase, 120);
    await tester.pumpAndSettle();
    await tester.tap(pastShowcase);
    await tester.pumpAndSettle();
    await tester.ensureVisible(registerBtn);
    await tester.pumpAndSettle();
    await tester.tap(registerBtn);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Registration closed'),
      ),
      findsOneWidget,
    );
    expect(backend.registrations.containsKey('userA_expired01'), isFalse);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('FR07/FR08/BR05 IndexedStack live refresh, cancel & re-register', (
    tester,
  ) async {
    final backend = _WidgetFakeBackend(events: eventDocuments, serverNow: now);
    final regService = RegistrationService(backend: backend, now: () => now);
    final openEvent = Event.fromFirestore('open01', eventDocuments['open01']!);
    final expiredEvent = Event.fromFirestore(
      'expired01',
      eventDocuments['expired01']!,
    );

    // Seed a User B registration for isolation verification.
    backend.registrations['userB_expired01'] = {
      'userId': 'userB',
      'eventId': expiredEvent.id,
      'status': 'active',
      'createdAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: _TestTabs(
          eventService: buildEventService(),
          registrationService: regService,
          userId: 'userA',
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Initially My Registrations is empty for userA (userB's record is hidden).
    await tester.tap(find.byIcon(Icons.bookmark_outline));
    await tester.pumpAndSettle();
    expect(find.text('No active registrations yet.'), findsOneWidget);
    expect(find.text('Past Showcase'), findsNothing);

    // Switch to Events, register for Flutter Workshop, then switch back to
    // My Registrations — IndexedStack auto-refreshes via RegistrationService.changes.
    await tester.tap(find.byIcon(Icons.event));
    await tester.pumpAndSettle();
    await tester.tap(find.text(openEvent.title));
    await tester.pumpAndSettle();
    final registerBtn = find.widgetWithText(FilledButton, 'Register');
    await tester.ensureVisible(registerBtn);
    await tester.pumpAndSettle();
    await tester.tap(registerBtn);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.bookmark_outline));
    await tester.pumpAndSettle();
    expect(find.text('Flutter Workshop'), findsOneWidget);
    expect(find.text('15 Jan 2027, 9:00 AM MYT'), findsOneWidget);
    expect(find.text('KICT Hall'), findsOneWidget);
    expect(find.text('Past Showcase'), findsNothing);

    // Cancel -> Keep Registration leaves the record intact.
    final cancelBtn = find.widgetWithText(
      OutlinedButton,
      'Cancel Registration',
    );
    await tester.ensureVisible(cancelBtn);
    await tester.pumpAndSettle();
    await tester.tap(cancelBtn);
    await tester.pumpAndSettle();
    expect(find.text('Cancel Registration?'), findsOneWidget);
    await tester.tap(find.text('Keep Registration'));
    await tester.pumpAndSettle();
    expect(find.text('Flutter Workshop'), findsOneWidget);
    expect(backend.registrations['userA_open01']?['status'], 'active');

    // Cancel -> Confirm Cancel shows loading and removes item.
    backend.transactionGate = Completer<void>();
    await tester.tap(cancelBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm Cancel'));
    await tester.pump();
    expect(find.text('Cancelling...'), findsOneWidget);

    backend.transactionGate!.complete();
    backend.transactionGate = null;
    await tester.pumpAndSettle();

    expect(find.text('Registration cancelled.'), findsOneWidget);
    expect(find.text('No active registrations yet.'), findsOneWidget);
    expect(backend.registrations['userA_open01']?['status'], 'cancelled');

    // BR05: re-registering reactivates the same document and refreshes My Registrations.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.event));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flutter Workshop'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(registerBtn);
    await tester.pumpAndSettle();
    await tester.tap(registerBtn);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.bookmark_outline));
    await tester.pumpAndSettle();
    expect(find.text('Flutter Workshop'), findsOneWidget);
    expect(backend.registrations['userA_open01']?['status'], 'active');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('My Registrations handles loading, error and retry cleanly', (
    tester,
  ) async {
    final backend = _WidgetFakeBackend(events: eventDocuments, serverNow: now);
    backend.registrations['userA_open01'] = {
      'userId': 'userA',
      'eventId': 'open01',
      'status': 'active',
      'createdAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),
    };
    backend.readGate = Completer<void>();
    backend.readError = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
    );
    final regService = RegistrationService(backend: backend, now: () => now);

    await tester.pumpWidget(
      MaterialApp(
        home: MyRegistrationsScreen(
          registrationService: regService,
          eventService: buildEventService(),
          userIdProvider: () => 'userA',
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    backend.readGate!.complete();
    backend.readGate = null;
    await tester.pumpAndSettle();
    expect(find.textContaining('Network unavailable'), findsOneWidget);
    expect(find.text('Try Again'), findsOneWidget);

    backend.readError = null;
    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();
    expect(find.text('Flutter Workshop'), findsOneWidget);
    expect(find.text('KICT Hall'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('offline errors on register and cancel do not crash', (
    tester,
  ) async {
    final backend = _WidgetFakeBackend(events: eventDocuments, serverNow: now);
    final regService = RegistrationService(backend: backend, now: () => now);
    final openEvent = Event.fromFirestore('open01', eventDocuments['open01']!);

    backend.transactionError = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: EventDetailsScreen(
          event: openEvent,
          registrationService: regService,
          userIdProvider: () => 'userA',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final registerBtn = find.widgetWithText(FilledButton, 'Register');
    await tester.ensureVisible(registerBtn);
    await tester.pumpAndSettle();
    await tester.tap(registerBtn);
    await tester.pumpAndSettle();
    expect(find.textContaining('Network unavailable'), findsWidgets);

    // Seed an active registration and verify failed cancel keeps the card.
    backend.transactionError = null;
    await regService.registerForEvent(userId: 'userA', event: openEvent);
    backend.transactionError = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MyRegistrationsScreen(
          registrationService: regService,
          eventService: buildEventService(),
          userIdProvider: () => 'userA',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final cancelBtn = find.widgetWithText(
      OutlinedButton,
      'Cancel Registration',
    );
    await tester.ensureVisible(cancelBtn);
    await tester.pumpAndSettle();
    await tester.tap(cancelBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm Cancel'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Network unavailable'), findsOneWidget);
    expect(find.text('Flutter Workshop'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(844, 390),
  ]) {
    testWidgets('responsive layout has zero exceptions at $size', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final backend = _WidgetFakeBackend(
        events: eventDocuments,
        serverNow: now,
      );
      final regService = RegistrationService(backend: backend, now: () => now);
      final openEvent = Event.fromFirestore(
        'open01',
        eventDocuments['open01']!,
      );
      await regService.registerForEvent(userId: 'userA', event: openEvent);

      await tester.pumpWidget(
        MaterialApp(
          home: _TestTabs(
            eventService: buildEventService(),
            registrationService: regService,
            userId: 'userA',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final titleFinder = find.text('Flutter Workshop');
      await tester.ensureVisible(titleFinder);
      await tester.pumpAndSettle();
      await tester.tap(titleFinder);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.bookmark_outline));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
    });
  }
}
