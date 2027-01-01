import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/event.dart';

/// Display only. Registration must still be checked against server time.
class EventLabels extends StatefulWidget {
  const EventLabels({super.key, required this.event});
  final Event event;

  @override
  State<EventLabels> createState() => _EventLabelsState();
}

class _EventLabelsState extends State<EventLabels> with WidgetsBindingObserver {
  Timer? timer;
  late bool open;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    updateDeadline();
  }

  @override
  void didUpdateWidget(EventLabels oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.event.registrationDeadline !=
        widget.event.registrationDeadline) {
      updateDeadline();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(updateDeadline);
  }

  void updateDeadline() {
    timer?.cancel();
    final remaining = widget.event.registrationDeadline.difference(
      DateTime.now(),
    );
    open = remaining > Duration.zero;
    if (open) {
      // Recheck long deadlines daily to stay within browser timer limits.
      const day = Duration(days: 1);
      timer = Timer(
        remaining > day ? day : remaining,
        () => setState(updateDeadline),
      );
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final category = widget.event.category;
    final color = switch (category.trim().toLowerCase()) {
      'academic' => const Color(0xFF1756A0),
      'sports' => const Color(0xFF14633F),
      'career' => const Color(0xFF7535A0),
      'religious' => const Color(0xFF895000),
      _ => const Color(0xFF455A64),
    };
    final statusColor = open
        ? const Color(0xFF00695C)
        : const Color(0xFFA33126);
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            category,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
        Text(
          open ? 'Registration open' : 'Registration closed',
          style: TextStyle(
            color: statusColor,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
