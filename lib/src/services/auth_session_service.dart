import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction over key-value secret persistence so [AuthSessionService]
/// is deterministic and unit-testable.
abstract class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Default [SecureKeyValueStore] backed by Android Keystore / iOS Keychain.
class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  const FlutterSecureKeyValueStore([
    this._storage = const FlutterSecureStorage(),
  ]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Persisted credential payload for silent session restoration when the
/// server-side `ci_session` cookie (2-hour TTL) expires.
class SavedAuthProfile {
  const SavedAuthProfile({
    required this.role,
    required this.actionUrl,
    required this.phoneField,
    required this.phone,
    required this.password,
    required this.submitField,
    required this.verified,
  });

  final String role;
  final String actionUrl;
  final String phoneField;
  final String phone;
  final String password;
  final String submitField;
  final bool verified;

  bool get isValid =>
      phone.isNotEmpty &&
      password.isNotEmpty &&
      actionUrl.startsWith('https://') &&
      phoneField.isNotEmpty &&
      submitField.isNotEmpty;

  SavedAuthProfile copyWith({bool? verified}) {
    return SavedAuthProfile(
      role: role,
      actionUrl: actionUrl,
      phoneField: phoneField,
      phone: phone,
      password: password,
      submitField: submitField,
      verified: verified ?? this.verified,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'role': role,
        'actionUrl': actionUrl,
        'phoneField': phoneField,
        'phone': phone,
        'password': password,
        'submitField': submitField,
        'verified': verified,
      };

  static SavedAuthProfile? fromJson(Map<String, dynamic> map) {
    final role = map['role'] as String?;
    final actionUrl = map['actionUrl'] as String?;
    final phoneField = map['phoneField'] as String?;
    final phone = map['phone'] as String?;
    final password = map['password'] as String?;
    final submitField = map['submitField'] as String?;
    final verified = map['verified'] as bool? ?? false;

    if (role == null ||
        actionUrl == null ||
        phoneField == null ||
        phone == null ||
        password == null ||
        submitField == null) {
      return null;
    }

    final profile = SavedAuthProfile(
      role: role,
      actionUrl: actionUrl,
      phoneField: phoneField,
      phone: phone,
      password: password,
      submitField: submitField,
      verified: verified,
    );
    return profile.isValid ? profile : null;
  }
}

/// Manages permanent login state across app restarts and server session timeouts.
class AuthSessionService {
  AuthSessionService([SecureKeyValueStore? store])
      : _store = store ?? const FlutterSecureKeyValueStore();

  static const String _storageKey = 'jobsinap_saved_auth_v1';

  final SecureKeyValueStore _store;
  SavedAuthProfile? _cached;

  SavedAuthProfile? get current => _cached;

  Future<SavedAuthProfile?> load() async {
    try {
      final raw = await _store.read(_storageKey);
      if (raw == null || raw.isEmpty) {
        _cached = null;
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _cached = SavedAuthProfile.fromJson(decoded);
      } else {
        _cached = null;
      }
    } catch (_) {
      _cached = null;
    }
    return _cached;
  }

  Future<void> savePending(SavedAuthProfile profile) async {
    if (!profile.isValid) return;
    final pending = profile.copyWith(verified: false);
    _cached = pending;
    await _store.write(_storageKey, jsonEncode(pending.toJson()));
  }

  Future<void> markVerified() async {
    final currentProfile = _cached;
    if (currentProfile == null || currentProfile.verified) return;
    final verifiedProfile = currentProfile.copyWith(verified: true);
    _cached = verifiedProfile;
    await _store.write(_storageKey, jsonEncode(verifiedProfile.toJson()));
  }

  Future<void> clear() async {
    _cached = null;
    try {
      await _store.delete(_storageKey);
    } catch (_) {
      // Ignore secure storage deletion failures.
    }
  }
}

