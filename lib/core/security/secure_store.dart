import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Key/value storage for credentials.
///
/// Tokens only ever live behind this interface. On a device it is the
/// Keychain (iOS, macOS) or EncryptedSharedPreferences (Android); the file and
/// memory implementations exist for tests and for platforms without a secure
/// enclave, where the app refuses to persist a session at all.
abstract class SecureStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);

  Future<void> deleteAll();
}

class PlatformSecureStore implements SecureStore {
  PlatformSecureStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<void> deleteAll() => _storage.deleteAll();
}

/// Used by tests, and by desktop builds that have no secure enclave: a session
/// saved here lasts only as long as the process.
class InMemorySecureStore implements SecureStore {
  final Map<String, String> _values = <String, String>{};

  Map<String, String> get snapshot => Map<String, String>.unmodifiable(_values);

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }

  @override
  Future<void> deleteAll() async {
    _values.clear();
  }
}
