import 'dart:async';

import 'package:campus_event_registration_app/screens/event_list_screen.dart';
import 'package:campus_event_registration_app/services/event_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final spinner = find.byType(CircularProgressIndicator);
  final empty = find.text('No events available.');
  final error = find.text('Unable to load events.');
  final retry = find.text('Try Again');

  Future<void> openList(
    WidgetTester tester,
    Future<EventDocuments> Function() read,
  ) {
    return tester.pumpWidget(
      MaterialApp(
        home: EventListScreen(eventService: EventService(readDocuments: read)),
      ),
    );
  }

  testWidgets('shows a spinner while a read is pending', (tester) async {
    final pending = Completer<EventDocuments>();
    await openList(tester, () => pending.future);
    await tester.pump(const Duration(seconds: 1));
    expect(spinner, findsOneWidget);
    expect(empty, findsNothing);
    expect(error, findsNothing);

    pending.complete({});
    await tester.pumpAndSettle();
    expect(spinner, findsNothing);
  });

  testWidgets('a successful empty read shows the empty message', (
    tester,
  ) async {
    await openList(tester, () async => {});
    await tester.pumpAndSettle();
    expect(empty, findsOneWidget);
    expect(spinner, findsNothing);
    expect(error, findsNothing);
    expect(retry, findsNothing);
  });

  testWidgets('a denied read shows an error and a retry button', (
    tester,
  ) async {
    await openList(tester, () async {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    });
    await tester.pumpAndSettle();
    expect(error, findsOneWidget);
    expect(retry, findsOneWidget);
    expect(empty, findsNothing);
    expect(spinner, findsNothing);
  });

  testWidgets('Try Again makes one new request and displays the event', (
    tester,
  ) async {
    var attempts = 0;
    final secondRead = Completer<EventDocuments>();
    await openList(tester, () async {
      attempts++;
      if (attempts == 1) {
        throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
      }
      return secondRead.future;
    });
    await tester.pumpAndSettle();
    expect(attempts, 1);
    await tester.tap(retry);
    await tester.pump();
    expect(attempts, 2);
    expect(spinner, findsOneWidget);
    expect(error, findsNothing);

    secondRead.complete({
      'event001': {
        'title': 'Flutter Workshop',
        'category': 'Academic',
        'description': 'Learn Flutter basics.',
        'venue': 'KICT Hall',
        'dateTime': Timestamp.fromDate(DateTime.utc(2027, 1, 15, 1)),
        'registrationDeadline': Timestamp.fromDate(
          DateTime.utc(2027, 1, 14, 10),
        ),
      },
    });
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Flutter Workshop'), findsOneWidget);
    expect(find.text('15 Jan 2027, 9:00 AM MYT'), findsOneWidget);
    expect(retry, findsNothing);
    expect(error, findsNothing);
    expect(spinner, findsNothing);
  });
}
