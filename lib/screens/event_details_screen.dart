import 'package:material_ui/material_ui.dart';

import '../models/event.dart';
import '../services/registration_service.dart';
import '../utils/event_time.dart';
import 'event_labels.dart';

class EventDetailsScreen extends StatefulWidget {
  final Event event;
  final RegistrationService? registrationService;
  final String? Function()? userIdProvider;

  const EventDetailsScreen({
    super.key,
    required this.event,
    this.registrationService,
    this.userIdProvider,
  });

  @override
  State<EventDetailsScreen> createState() => _EventDetailsScreenState();
}

class _EventDetailsScreenState extends State<EventDetailsScreen> {
  static const _primaryColor = Color(0xFF00695C);
  static const _errorColor = Color(0xFFA33126);

  late final RegistrationService _registrationService =
      widget.registrationService ?? RegistrationService();

  bool _isRegistered = false;
  bool _submitting = false;
  bool _listeningToChanges = false;
  bool _ignoreSelfChange = false;
  String? _feedbackMessage;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    if (widget.registrationService != null ||
        RegistrationService.isFirebaseInitialized) {
      _listeningToChanges = true;
      RegistrationService.changes.addListener(_onRegistrationsChanged);
      _loadRegistrationStatus();
    }
  }

  @override
  void dispose() {
    if (_listeningToChanges) {
      RegistrationService.changes.removeListener(_onRegistrationsChanged);
    }
    super.dispose();
  }

  void _onRegistrationsChanged() {
    if (_ignoreSelfChange || !mounted) return;
    _loadRegistrationStatus(clearSuccessIfCancelled: true);
  }

  String? _resolveUserId() =>
      _registrationService.currentUserId(widget.userIdProvider);

  Future<void> _loadRegistrationStatus({
    bool clearSuccessIfCancelled = false,
  }) async {
    final uid = _resolveUserId();
    if (uid == null || uid.trim().isEmpty) return;
    try {
      final registered = await _registrationService.isRegistered(
        userId: uid,
        eventId: widget.event.id,
      );
      if (!mounted) return;
      setState(() {
        _isRegistered = registered;
        if (clearSuccessIfCancelled && !registered && !_feedbackIsError) {
          _feedbackMessage = null;
        }
      });
    } catch (_) {
      // Keep event details accessible if the status check fails offline.
    }
  }

  Future<void> _register() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _feedbackMessage = null;
      _feedbackIsError = false;
    });
    _ignoreSelfChange = true;
    try {
      await _registrationService.registerForEvent(
        userId: _resolveUserId(),
        event: widget.event,
      );
      if (!mounted) return;
      final message = 'Successfully registered for ${widget.event.title}.';
      setState(() {
        _isRegistered = true;
        _feedbackMessage = message;
        _feedbackIsError = false;
      });
      _showSnackBar(message, isError: false);
    } on RegistrationException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.code == RegistrationErrorCode.alreadyRegistered) {
          _isRegistered = true;
        }
        _feedbackMessage = e.message;
        _feedbackIsError = true;
      });
      _showSnackBar(e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      const message = 'Could not complete registration. Please try again.';
      setState(() {
        _feedbackMessage = message;
        _feedbackIsError = true;
      });
      _showSnackBar(message, isError: true);
    } finally {
      _ignoreSelfChange = false;
      if (mounted) setState(() => _submitting = false);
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

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F9),
      appBar: AppBar(
        backgroundColor: _primaryColor,
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Text(
          'Event Details',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  EventLabels(event: event),
                  const SizedBox(height: 16),
                  Text(
                    event.title,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'About this event',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    event.description,
                    style: const TextStyle(fontSize: 16, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    color: Colors.white,
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _buildInfoRow(
                            Icons.calendar_today_outlined,
                            'Date & Time',
                            formatMyt(event.dateTime),
                          ),
                          const Divider(height: 32),
                          _buildInfoRow(
                            Icons.location_on_outlined,
                            'Venue',
                            event.venue,
                          ),
                          const Divider(height: 32),
                          _buildInfoRow(
                            Icons.access_time,
                            'Registration Deadline',
                            formatMyt(event.registrationDeadline),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_isRegistered) ...[
                    _buildBanner(
                      icon: Icons.check_circle_outline,
                      message: 'You are registered for this event.',
                      color: _primaryColor,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_feedbackMessage != null) ...[
                    _buildBanner(
                      icon: _feedbackIsError
                          ? Icons.error_outline
                          : Icons.task_alt,
                      message: _feedbackMessage!,
                      color: _feedbackIsError ? _errorColor : _primaryColor,
                    ),
                    const SizedBox(height: 12),
                  ],
                  // Intentionally stays tappable so duplicate and deadline checks
                  // run through RegistrationService and Firestore (BR02, BR03).
                  FilledButton(
                    onPressed: _submitting ? null : _register,
                    style: FilledButton.styleFrom(
                      backgroundColor: _primaryColor,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _submitting
                        ? const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(width: 10),
                              Text('Registering...'),
                            ],
                          )
                        : const Text(
                            'Register',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBanner({
    required IconData icon,
    required String message,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: _primaryColor, size: 26),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 13, color: Color(0xFF546E7A)),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
