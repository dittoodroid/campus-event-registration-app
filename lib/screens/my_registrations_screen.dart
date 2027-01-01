import 'package:material_ui/material_ui.dart';

import '../models/registration.dart';
import '../services/event_service.dart';
import '../services/registration_service.dart';
import '../utils/event_time.dart';

/// Displays only the signed-in student's active registrations with cancellation (FR07, FR08).
class MyRegistrationsScreen extends StatefulWidget {
  const MyRegistrationsScreen({
    super.key,
    this.registrationService,
    this.eventService,
    this.userIdProvider,
  });

  final RegistrationService? registrationService;
  final EventService? eventService;
  final String? Function()? userIdProvider;

  @override
  State<MyRegistrationsScreen> createState() => _MyRegistrationsScreenState();
}

class _MyRegistrationsScreenState extends State<MyRegistrationsScreen> {
  static const _primaryColor = Color(0xFF00695C);
  static const _errorColor = Color(0xFFA33126);

  late final RegistrationService _registrationService =
      widget.registrationService ?? RegistrationService();

  bool _loading = true;
  bool _ignoreSelfChange = false;
  Object? _loadError;
  List<Registration> _registrations = const [];
  final Set<String> _cancellingEventIds = <String>{};
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    RegistrationService.changes.addListener(_onRegistrationsChanged);
    _loadRegistrations();
  }

  @override
  void dispose() {
    RegistrationService.changes.removeListener(_onRegistrationsChanged);
    super.dispose();
  }

  void _onRegistrationsChanged() {
    if (_ignoreSelfChange || !mounted) return;
    _loadRegistrations(showSpinner: false);
  }

  String? _resolveUserId() =>
      _registrationService.currentUserId(widget.userIdProvider);

  Future<void> _loadRegistrations({bool showSpinner = true}) async {
    final token = ++_loadToken;
    if (showSpinner) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final fetched = await _registrationService.getUserRegistrations(
        _resolveUserId(),
      );
      final hydrated = await _hydrateAndSort(fetched);
      if (!mounted || token != _loadToken) return;
      setState(() {
        _registrations = hydrated;
        _loadError = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    }
  }

  Future<List<Registration>> _hydrateAndSort(
    List<Registration> registrations,
  ) async {
    if (registrations.isEmpty) return registrations;
    final eventService =
        widget.eventService ??
        (RegistrationService.isFirebaseInitialized ? EventService() : null);
    var enriched = registrations;
    if (eventService != null) {
      try {
        final events = await eventService.getEvents();
        final byId = {for (final event in events) event.id: event};
        enriched = [
          for (final reg in registrations)
            byId.containsKey(reg.eventId)
                ? reg.withEvent(byId[reg.eventId]!)
                : reg,
        ];
      } catch (_) {
        // Keep registration IDs visible even if event details fail to load.
      }
    }
    enriched.sort((a, b) {
      final aDate = a.event?.dateTime;
      final bDate = b.event?.dateTime;
      if (aDate != null && bDate != null) {
        final byEventDate = aDate.compareTo(bDate);
        if (byEventDate != 0) return byEventDate;
      } else if (aDate != null) {
        return -1;
      } else if (bDate != null) {
        return 1;
      }
      final aUpdated = a.updatedAt ?? a.createdAt;
      final bUpdated = b.updatedAt ?? b.createdAt;
      if (aUpdated != null && bUpdated != null) {
        final byUpdated = bUpdated.compareTo(aUpdated);
        if (byUpdated != 0) return byUpdated;
      }
      return a.id.compareTo(b.id);
    });
    return enriched;
  }

  Future<void> _confirmAndCancel(Registration registration) async {
    if (_cancellingEventIds.contains(registration.eventId)) return;
    final title = registration.event?.title ?? registration.eventId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel Registration?'),
        content: Text(
          'Are you sure you want to cancel your registration for "$title"? '
          'You can register again before the deadline.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep Registration'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: _errorColor,
              foregroundColor: Colors.white,
            ),
            child: const Text('Confirm Cancel'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _cancellingEventIds.add(registration.eventId));
    _ignoreSelfChange = true;
    try {
      await _registrationService.cancelRegistration(
        userId: _resolveUserId(),
        eventId: registration.eventId,
      );
      if (!mounted) return;
      setState(() {
        _registrations = _registrations
            .where((item) => item.eventId != registration.eventId)
            .toList(growable: false);
      });
      _showSnackBar('Registration cancelled.', isError: false);
    } on RegistrationException catch (e) {
      if (!mounted) return;
      _showSnackBar(e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      _showSnackBar(
        'Could not cancel registration. Please try again.',
        isError: true,
      );
    } finally {
      _ignoreSelfChange = false;
      if (mounted) {
        setState(() => _cancellingEventIds.remove(registration.eventId));
      }
    }
  }

  void _showSnackBar(String message, {required bool isError}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? _errorColor : _primaryColor,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Color _categoryColor(String category) {
    return switch (category.trim().toLowerCase()) {
      'academic' => const Color(0xFF1756A0),
      'sports' => const Color(0xFF14633F),
      'career' => const Color(0xFF7535A0),
      'religious' => const Color(0xFF895000),
      _ => const Color(0xFF455A64),
    };
  }

  Widget _buildRegistrationCard(Registration registration) {
    final isCancelling = _cancellingEventIds.contains(registration.eventId);
    final event = registration.event;
    final category = event?.category;
    final categoryColor = category != null ? _categoryColor(category) : null;
    final recordedAt = registration.updatedAt ?? registration.createdAt;

    return Card(
      key: ValueKey(registration.id),
      margin: const EdgeInsets.only(bottom: 16),
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (category != null && categoryColor != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: categoryColor.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      category,
                      style: TextStyle(
                        color: categoryColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                const Text(
                  'Registered',
                  style: TextStyle(
                    color: _primaryColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              event?.title ?? registration.eventId,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (event != null) ...[
              _info(Icons.calendar_today_outlined, formatMyt(event.dateTime)),
              const SizedBox(height: 8),
              _info(Icons.location_on_outlined, event.venue),
              const SizedBox(height: 8),
            ],
            if (recordedAt != null) ...[
              _info(
                Icons.check_circle_outline,
                'Registered: ${formatMyt(recordedAt)}',
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: isCancelling
                    ? null
                    : () => _confirmAndCancel(registration),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _errorColor,
                  side: BorderSide(
                    color: isCancelling
                        ? _errorColor.withValues(alpha: 0.4)
                        : _errorColor,
                  ),
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: isCancelling
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _errorColor,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text('Cancelling...'),
                        ],
                      )
                    : const Text(
                        'Cancel Registration',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _info(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: _primaryColor),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      final error = _loadError;
      final message = error is RegistrationException
          ? error.message
          : 'Unable to load your registrations.';
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 40, color: _errorColor),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loadRegistrations,
                child: const Text('Try Again'),
              ),
            ],
          ),
        ),
      );
    }
    if (_registrations.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bookmark_border, size: 48, color: Color(0xFF546E7A)),
              SizedBox(height: 12),
              Text(
                'No active registrations yet.',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 8),
              Text(
                'Explore upcoming campus events and register before the deadline.',
                style: TextStyle(color: Color(0xFF546E7A)),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _registrations.length,
      itemBuilder: (context, index) =>
          _buildRegistrationCard(_registrations[index]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F9),
      appBar: AppBar(
        backgroundColor: _primaryColor,
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Text(
          'My Registrations',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh registrations',
            onPressed: _loadRegistrations,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: _buildBody(),
          ),
        ),
      ),
    );
  }
}
