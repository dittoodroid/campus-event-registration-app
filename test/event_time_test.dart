import 'package:campus_event_registration_app/utils/event_time.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('UTC and device-local representations show the same Malaysia time', () {
    final workshop = DateTime.utc(2027, 1, 15, 1);
    expect(formatMyt(workshop), '15 Jan 2027, 9:00 AM MYT');
    expect(formatMyt(workshop.toLocal()), '15 Jan 2027, 9:00 AM MYT');
  });

  test('Malaysia midnight rolls over to the next year', () {
    expect(
      formatMyt(DateTime.utc(2026, 12, 31, 16)),
      '01 Jan 2027, 12:00 AM MYT',
    );
  });
}
