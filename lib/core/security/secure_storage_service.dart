import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../errors/app_exception.dart';

/// Abstraction over platform encrypted key-value storage.
abstract interface class SecureStorageService {
  Future<String?> read(String key);
  Future<void> write({required String key, required String value});
  Future<void> delete(String key);
  Future<void> deleteAll();
  Future<bool> containsKey(String key);
}

/// Production implementation backed by Android KeyStore (AES-GCM + RSA-OAEP)
/// and iOS Keychain via `flutter_secure_storage`.
class FlutterSecureStorageService implements SecureStorageService {
  FlutterSecureStorageService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                resetOnError: true,
              ),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (error) {
      throw StorageException(
        message: 'Failed to read secure storage entry.',
        cause: error,
      );
    }
  }

  @override
  Future<void> write({required String key, required String value}) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (error) {
      throw StorageException(
        message: 'Failed to persist secure storage entry.',
        cause: error,
      );
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (error) {
      throw StorageException(
        message: 'Failed to remove secure storage entry.',
        cause: error,
      );
    }
  }

  @override
  Future<void> deleteAll() async {
    try {
      await _storage.deleteAll();
    } catch (error) {
      throw StorageException(
        message: 'Failed to clear secure storage.',
        cause: error,
      );
    }
  }

  @override
  Future<bool> containsKey(String key) async {
    try {
      return await _storage.containsKey(key: key);
    } catch (error) {
      throw StorageException(
        message: 'Failed to inspect secure storage.',
        cause: error,
      );
    }
  }
}

/// Lightweight in-memory implementation intended for automated unit/widget tests.
class InMemorySecureStorageService implements SecureStorageService {
  InMemorySecureStorageService([Map<String, String>? initialValues])
      : _store = Map<String, String>.from(initialValues ?? const {});

  final Map<String, String> _store;

  @override
  Future<bool> containsKey(String key) async => _store.containsKey(key);

  @override
  Future<void> delete(String key) async {
    _store.remove(key);
  }

  @override
  Future<void> deleteAll() async {
    _store.clear();
  }

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> write({required String key, required String value}) async {
    _store[key] = value;
  }
}
