import 'package:intl/intl.dart';

final _eventFormat = DateFormat('dd MMM yyyy, h:mm a', 'en_US');

/// Display only. Keep the original instant for sorting and deadline checks.
String formatMyt(DateTime instant) {
  final wallTime = instant.toUtc().add(const Duration(hours: 8));
  return '${_eventFormat.format(wallTime)} MYT';
}
