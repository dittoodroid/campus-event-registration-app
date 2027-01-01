import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../models/event.dart';
import '../models/registration.dart';

/// Categorised failure reasons for registration actions.
enum RegistrationErrorCode {
  unauthenticated,
  alreadyRegistered,
  registrationClosed,
  eventNotFound,
  notFound,
  permissionDenied,
  networkError,
  invalidData,
  unknown,
}

/// User-facing exception thrown by [RegistrationService].
class RegistrationException implements Exception {
  final RegistrationErrorCode code;
  final String message;

  const RegistrationException(this.code, this.message);

  @override
  String toString() => message;
}

/// Minimal transaction contract so business rules can be tested without Firebase.
abstract class RegistrationTransaction {
  Future<Map<String, dynamic>?> getEvent(String eventId);
  Future<Map<String, dynamic>?> getRegistration(String registrationId);
  void createRegistration(String registrationId, Map<String, dynamic> data);
  void updateRegistration(String registrationId, Map<String, dynamic> data);
}

/// Storage contract backing [RegistrationService].
abstract class RegistrationBackend {
  Future<T> runTransaction<T>(
    Future<T> Function(RegistrationTransaction tx) action,
  );
  Future<Map<String, Map<String, dynamic>>> getRegistrationsForUser(
    String userId,
  );
  Future<Map<String, dynamic>?> getRegistrationById(String registrationId);
  Object serverTimestamp();
}

class _FirestoreRegistrationTransaction implements RegistrationTransaction {
  final FirebaseFirestore _firestore;
  final Transaction _transaction;

  const _FirestoreRegistrationTransaction(this._firestore, this._transaction);

  @override
  Future<Map<String, dynamic>?> getEvent(String eventId) async {
    final snapshot = await _transaction.get(
      _firestore.collection('events').doc(eventId),
    );
    return snapshot.exists ? snapshot.data() : null;
  }

  @override
  Future<Map<String, dynamic>?> getRegistration(String registrationId) async {
    final snapshot = await _transaction.get(
      _firestore.collection('registrations').doc(registrationId),
    );
    return snapshot.exists ? snapshot.data() : null;
  }

  @override
  void createRegistration(String registrationId, Map<String, dynamic> data) {
    _transaction.set(
      _firestore.collection('registrations').doc(registrationId),
      data,
    );
  }

  @override
  void updateRegistration(String registrationId, Map<String, dynamic> data) {
    _transaction.update(
      _firestore.collection('registrations').doc(registrationId),
      data,
    );
  }
}

/// Production Cloud Firestore backend. Resolves `FirebaseFirestore.instance`
/// lazily so constructing [RegistrationService] in tests without Firebase init
/// never throws.
class FirestoreRegistrationBackend implements RegistrationBackend {
  const FirestoreRegistrationBackend();

  @override
  Future<T> runTransaction<T>(
    Future<T> Function(RegistrationTransaction tx) action,
  ) {
    final firestore = FirebaseFirestore.instance;
    return firestore.runTransaction(
      (transaction) =>
          action(_FirestoreRegistrationTransaction(firestore, transaction)),
    );
  }

  @override
  Future<Map<String, Map<String, dynamic>>> getRegistrationsForUser(
    String userId,
  ) async {
    // Required by firestore.rules `allow list` and avoids a composite index.
    final snapshot = await FirebaseFirestore.instance
        .collection('registrations')
        .where('userId', isEqualTo: userId)
        .get();
    return {for (final doc in snapshot.docs) doc.id: doc.data()};
  }

  @override
  Future<Map<String, dynamic>?> getRegistrationById(
    String registrationId,
  ) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('registrations')
        .doc(registrationId)
        .get();
    return snapshot.exists ? snapshot.data() : null;
  }

  @override
  Object serverTimestamp() => FieldValue.serverTimestamp();
}

/// Handles FR06–FR08 and BR01–BR05 aligned with `firestore.rules`.
class RegistrationService {
  /// Increments after every committed register or cancel so screens inside
  /// `HomeScreen`'s `IndexedStack` refresh without coupling tab widgets.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  /// Whether the default Firebase app has been initialised in this process.
  static bool get isFirebaseInitialized => Firebase.apps.isNotEmpty;

  final RegistrationBackend _backend;
  final DateTime Function() _now;

  RegistrationService({RegistrationBackend? backend, DateTime Function()? now})
    : _backend = backend ?? const FirestoreRegistrationBackend(),
      _now = now ?? DateTime.now;

  /// Resolve the active user ID via an optional test override or Firebase Auth.
  String? currentUserId([String? Function()? override]) {
    if (override != null) return override();
    return Firebase.apps.isNotEmpty
        ? FirebaseAuth.instance.currentUser?.uid
        : null;
  }

  String _requireUserId(
    String? userId, {
    String message = 'Please sign in to register for events.',
  }) {
    final uid = userId?.trim();
    if (uid == null || uid.isEmpty) {
      throw RegistrationException(
        RegistrationErrorCode.unauthenticated,
        message,
      );
    }
    return uid;
  }

  /// Register [userId] for [event] inside a transaction (BR01–BR05).
  ///
  /// On create, writes exactly `userId`, `eventId`, `status`, `createdAt`, and
  /// `updatedAt`. On reactivation of a cancelled record, updates only `status`
  /// and `updatedAt` to satisfy `firestore.rules`.
  Future<Registration> registerForEvent({
    required String? userId,
    required Event event,
  }) async {
    final uid = _requireUserId(userId);
    final regId = Registration.documentId(uid, event.id);

    try {
      final result = await _backend.runTransaction<Registration>((tx) async {
        // Firestore transactions require all reads before any writes.
        final eventData = await tx.getEvent(event.id);
        final existingData = await tx.getRegistration(regId);

        if (eventData == null) {
          throw const RegistrationException(
            RegistrationErrorCode.eventNotFound,
            'This event is no longer available.',
          );
        }

        final latestEvent = Event.fromFirestore(event.id, eventData);
        DateTime? existingCreatedAt;

        if (existingData != null) {
          if (existingData['userId'] != uid) {
            throw const RegistrationException(
              RegistrationErrorCode.permissionDenied,
              'You do not have permission to modify this registration.',
            );
          }
          final existingStatus = existingData['status'];
          if (existingStatus == null ||
              existingStatus == RegistrationStatus.active.firestoreValue) {
            throw const RegistrationException(
              RegistrationErrorCode.alreadyRegistered,
              'You are already registered',
            );
          }
          if (existingStatus != RegistrationStatus.cancelled.firestoreValue) {
            throw FormatException(
              'Registration $regId has invalid status: $existingStatus.',
            );
          }
          final rawCreatedAt = existingData['createdAt'];
          if (rawCreatedAt is Timestamp) {
            existingCreatedAt = rawCreatedAt.toDate().toUtc();
          }
        }

        final nowUtc = _now().toUtc();
        final deadlineUtc = latestEvent.registrationDeadline.toUtc();
        if (!nowUtc.isBefore(deadlineUtc)) {
          throw const RegistrationException(
            RegistrationErrorCode.registrationClosed,
            'Registration closed',
          );
        }

        final serverNow = _backend.serverTimestamp();
        if (existingData != null) {
          // Reactivate cancelled record modifying only status and updatedAt (BR05).
          tx.updateRegistration(regId, {
            'status': RegistrationStatus.active.firestoreValue,
            'updatedAt': serverNow,
          });
        } else {
          // Create record with the exact five fields required by firestore.rules.
          tx.createRegistration(regId, {
            'userId': uid,
            'eventId': latestEvent.id,
            'status': RegistrationStatus.active.firestoreValue,
            'createdAt': serverNow,
            'updatedAt': serverNow,
          });
        }

        return Registration(
          id: regId,
          userId: uid,
          eventId: latestEvent.id,
          status: RegistrationStatus.active,
          createdAt: existingCreatedAt ?? nowUtc,
          updatedAt: nowUtc,
          event: latestEvent,
        );
      });
      changes.value++;
      return result;
    } on RegistrationException {
      rethrow;
    } on FirebaseException catch (e) {
      throw _mapRegisterFirebaseError(e);
    } on FormatException {
      throw const RegistrationException(
        RegistrationErrorCode.invalidData,
        'Event data is invalid. Please try again later.',
      );
    }
  }

  /// Fetch only active registrations owned by [userId] (FR07, BR04).
  Future<List<Registration>> getUserRegistrations(String? userId) async {
    final uid = _requireUserId(
      userId,
      message: 'Please sign in to view your registrations.',
    );

    try {
      final documents = await _backend.getRegistrationsForUser(uid);
      final registrations = <Registration>[];
      for (final entry in documents.entries) {
        final registration = Registration.fromFirestore(entry.key, entry.value);
        if (registration.userId == uid && registration.isActive) {
          registrations.add(registration);
        }
      }
      registrations.sort(_compareRegistrations);
      return registrations;
    } on RegistrationException {
      rethrow;
    } on FirebaseException catch (e) {
      throw _mapReadFirebaseError(e);
    } on FormatException {
      throw const RegistrationException(
        RegistrationErrorCode.invalidData,
        'Registration data is invalid. Please try again later.',
      );
    }
  }

  /// Check whether [userId] currently holds an active registration for [eventId].
  Future<bool> isRegistered({
    required String? userId,
    required String eventId,
  }) async {
    final uid = userId?.trim();
    if (uid == null || uid.isEmpty) return false;
    final data = await _backend.getRegistrationById(
      Registration.documentId(uid, eventId),
    );
    if (data == null) return false;
    return data['userId'] == uid &&
        data['status'] == RegistrationStatus.active.firestoreValue;
  }

  /// Soft-cancel [userId]'s registration for [eventId] by updating only `status`
  /// and `updatedAt` (FR08, BR04, BR05, `firestore.rules`).
  Future<void> cancelRegistration({
    required String? userId,
    required String eventId,
  }) async {
    final uid = _requireUserId(
      userId,
      message: 'Please sign in to cancel registrations.',
    );
    final regId = Registration.documentId(uid, eventId);

    try {
      await _backend.runTransaction<void>((tx) async {
        final existing = await tx.getRegistration(regId);
        if (existing == null) {
          throw const RegistrationException(
            RegistrationErrorCode.notFound,
            'Registration not found.',
          );
        }
        if (existing['userId'] != uid) {
          throw const RegistrationException(
            RegistrationErrorCode.permissionDenied,
            'You can only cancel your own registrations.',
          );
        }
        if (existing['status'] == RegistrationStatus.cancelled.firestoreValue) {
          throw const RegistrationException(
            RegistrationErrorCode.notFound,
            'This registration has already been cancelled.',
          );
        }
        tx.updateRegistration(regId, {
          'status': RegistrationStatus.cancelled.firestoreValue,
          'updatedAt': _backend.serverTimestamp(),
        });
      });
      changes.value++;
    } on RegistrationException {
      rethrow;
    } on FirebaseException catch (e) {
      throw _mapCancelFirebaseError(e);
    }
  }

  int _compareRegistrations(Registration a, Registration b) {
    final aTime = a.updatedAt ?? a.createdAt;
    final bTime = b.updatedAt ?? b.createdAt;
    if (aTime != null && bTime != null) {
      final byTime = bTime.compareTo(aTime);
      if (byTime != 0) return byTime;
    } else if (aTime != null) {
      return -1;
    } else if (bTime != null) {
      return 1;
    }
    return a.id.compareTo(b.id);
  }

  RegistrationException _mapRegisterFirebaseError(FirebaseException e) {
    return switch (e.code) {
      'permission-denied' => const RegistrationException(
        RegistrationErrorCode.registrationClosed,
        'Registration closed',
      ),
      'unavailable' ||
      'network-request-failed' ||
      'deadline-exceeded' => const RegistrationException(
        RegistrationErrorCode.networkError,
        'Network unavailable. Please check your internet connection and try again.',
      ),
      'unauthenticated' => const RegistrationException(
        RegistrationErrorCode.unauthenticated,
        'Please sign in to register for events.',
      ),
      _ => const RegistrationException(
        RegistrationErrorCode.unknown,
        'Could not complete registration. Please try again.',
      ),
    };
  }

  RegistrationException _mapReadFirebaseError(FirebaseException e) {
    return switch (e.code) {
      'permission-denied' => const RegistrationException(
        RegistrationErrorCode.permissionDenied,
        'You do not have permission to view these registrations.',
      ),
      'unavailable' ||
      'network-request-failed' ||
      'deadline-exceeded' => const RegistrationException(
        RegistrationErrorCode.networkError,
        'Network unavailable. Please check your internet connection and try again.',
      ),
      'unauthenticated' => const RegistrationException(
        RegistrationErrorCode.unauthenticated,
        'Please sign in to view your registrations.',
      ),
      _ => const RegistrationException(
        RegistrationErrorCode.unknown,
        'Unable to load your registrations. Please try again.',
      ),
    };
  }

  RegistrationException _mapCancelFirebaseError(FirebaseException e) {
    return switch (e.code) {
      'permission-denied' => const RegistrationException(
        RegistrationErrorCode.permissionDenied,
        'You can only cancel your own registrations.',
      ),
      'unavailable' ||
      'network-request-failed' ||
      'deadline-exceeded' => const RegistrationException(
        RegistrationErrorCode.networkError,
        'Network unavailable. Please check your internet connection and try again.',
      ),
      'unauthenticated' => const RegistrationException(
        RegistrationErrorCode.unauthenticated,
        'Please sign in to cancel registrations.',
      ),
      _ => const RegistrationException(
        RegistrationErrorCode.unknown,
        'Could not cancel registration. Please try again.',
      ),
    };
  }
}
