import 'package:campus_event_registration_app/screens/event_list_screen.dart';
import 'package:campus_event_registration_app/services/event_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // Sample catalogue in expected chronological order, with explicit UTC input.
  final records = [
    (
      'Innovatex Showcase FYP2',
      'MPH Hall',
      'Academic',
      '2026-12-28T02:00Z',
      '2026-12-27T10:00Z',
      '28 Dec 2026, 10:00 AM MYT',
      '27 Dec 2026, 6:00 PM MYT',
    ),
    (
      'Flutter Workshop',
      'KICT Hall',
      'Academic',
      '2027-01-15T01:00Z',
      '2027-01-14T10:00Z',
      '15 Jan 2027, 9:00 AM MYT',
      '14 Jan 2027, 6:00 PM MYT',
    ),
    (
      'Career Talk 2027',
      'ICC Main Auditorium',
      'Career',
      '2027-01-17T02:00Z',
      '2027-01-16T10:00Z',
      '17 Jan 2027, 10:00 AM MYT',
      '16 Jan 2027, 6:00 PM MYT',
    ),
    (
      'Inter Mahallah Football Tournament',
      'Saidina Hamzah IIUM Stadium',
      'Sports',
      '2027-01-20T08:00Z',
      '2027-01-18T15:59Z',
      '20 Jan 2027, 4:00 PM MYT',
      '18 Jan 2027, 11:59 PM MYT',
    ),
    (
      'Ceramah from Mufti Menk',
      'IIUM Mosque',
      'Religious',
      '2027-01-22T12:30Z',
      '2027-01-21T10:00Z',
      '22 Jan 2027, 8:30 PM MYT',
      '21 Jan 2027, 6:00 PM MYT',
    ),
  ];
  final documents = {
    for (final r in records.reversed)
      r.$1: {
        'title': r.$1,
        'venue': r.$2,
        'category': r.$3,
        'description': 'About ${r.$1}',
        'dateTime': Timestamp.fromDate(DateTime.parse(r.$4)),
        'registrationDeadline': Timestamp.fromDate(DateTime.parse(r.$5)),
      },
  };

  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(844, 390),
  ]) {
    testWidgets('five events, details and back navigation at $size', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var reads = 0;
      final service = EventService(
        readDocuments: () async {
          reads++;
          return documents;
        },
      );
      await tester.pumpWidget(
        MaterialApp(home: EventListScreen(eventService: service)),
      );
      await tester.pumpAndSettle();
      for (final r in records) {
        final title = find.text(r.$1);
        await tester.scrollUntilVisible(title, 100);
        await tester.pumpAndSettle();
        expect(find.text(r.$6), findsOneWidget);
        await tester.tap(title);
        await tester.pumpAndSettle();
        expect(find.text('Event Details'), findsOneWidget);
        expect(title, findsOneWidget);
        expect(find.text(r.$2), findsOneWidget);
        expect(find.text(r.$3), findsOneWidget);
        expect(find.text('About ${r.$1}'), findsOneWidget);
        await tester.ensureVisible(find.text(r.$7));
        await tester.pumpAndSettle();
        expect(find.text(r.$7).hitTestable(), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(reads, 1);
      await tester.tap(find.byTooltip('Refresh events'));
      await tester.pumpAndSettle();
      expect(reads, 2);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('open and closed labels follow the deadline', (tester) async {
    final now = DateTime.now();
    final service = EventService(
      readDocuments: () async => {
        for (final days in [-1, 1])
          '$days': {
            ...documents.values.first,
            'registrationDeadline': Timestamp.fromDate(
              now.add(Duration(days: days)),
            ),
          },
      },
    );
    await tester.pumpWidget(
      MaterialApp(home: EventListScreen(eventService: service)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Registration open'), findsOneWidget);
    expect(find.text('Registration closed'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
