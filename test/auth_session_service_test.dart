import 'package:flutter_test/flutter_test.dart';
import 'package:jobsinap/src/services/auth_session_service.dart';

class _InMemoryStore implements SecureKeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<void> delete(String key) async {
    _data.remove(key);
  }

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async {
    _data[key] = value;
  }
}

void main() {
  group('AuthSessionService', () {
    test('saves pending profile, verifies it, and persists across loads',
        () async {
      final store = _InMemoryStore();
      final service = AuthSessionService(store);

      await service.savePending(
        const SavedAuthProfile(
          role: 'candidate',
          actionUrl: 'https://jobsinap.com/Login',
          phoneField: 'phone',
          phone: '9876543210',
          password: 'secret#password',
          submitField: 'login',
          verified: false,
        ),
      );

      expect(service.current, isNotNull);
      expect(service.current!.verified, isFalse);

      await service.markVerified();
      expect(service.current!.verified, isTrue);

      final reloadedService = AuthSessionService(store);
      final loaded = await reloadedService.load();
      expect(loaded, isNotNull);
      expect(loaded!.verified, isTrue);
      expect(loaded.phone, '9876543210');
      expect(loaded.password, 'secret#password');
      expect(loaded.role, 'candidate');
    });

    test('clear wipes persisted credentials on logout', () async {
      final store = _InMemoryStore();
      final service = AuthSessionService(store);

      await service.savePending(
        const SavedAuthProfile(
          role: 'recruiter',
          actionUrl: 'https://jobsinap.com/index.phplogin/recruiter_login',
          phoneField: 'company_phone',
          phone: '9123456789',
          password: 'pass',
          submitField: 'e_login',
          verified: false,
        ),
      );
      await service.markVerified();
      await service.clear();

      expect(service.current, isNull);
      final reloaded = await AuthSessionService(store).load();
      expect(reloaded, isNull);
    });

    test('rejects invalid or non-https profiles', () async {
      final store = _InMemoryStore();
      final service = AuthSessionService(store);

      await service.savePending(
        const SavedAuthProfile(
          role: 'candidate',
          actionUrl: 'http://jobsinap.com/Login',
          phoneField: 'phone',
          phone: '9876543210',
          password: 'pass',
          submitField: 'login',
          verified: false,
        ),
      );

      expect(service.current, isNull);
    });
  });
}

