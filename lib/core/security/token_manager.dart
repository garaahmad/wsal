import 'dart:convert';

import '../../features/auth/data/models/auth_tokens.dart';
import '../../shared/models/user_model.dart';
import '../constants/app_constants.dart';
import 'secure_storage_service.dart';

/// Coordinates encrypted persistence of access/refresh tokens and cached session user.
class TokenManager {
  TokenManager(this._storage);

  final SecureStorageService _storage;

  Future<AuthTokens?> readTokens() async {
    final accessToken = await _storage.read(AppConstants.accessTokenKey);
    if (accessToken == null || accessToken.trim().isEmpty) {
      return null;
    }

    final refreshToken = await _storage.read(AppConstants.refreshTokenKey);
    final tokenType =
        await _storage.read(AppConstants.tokenTypeKey) ?? 'Bearer';
    final rawExpiry = await _storage.read(AppConstants.tokenExpiryKey);

    return AuthTokens(
      accessToken: accessToken.trim(),
      refreshToken:
          refreshToken != null && refreshToken.trim().isNotEmpty
              ? refreshToken.trim()
              : null,
      tokenType: tokenType.trim().isEmpty ? 'Bearer' : tokenType.trim(),
      expiresAt: rawExpiry != null ? DateTime.tryParse(rawExpiry)?.toUtc() : null,
    );
  }

  Future<String?> readAccessToken() async {
    final tokens = await readTokens();
    return tokens?.accessToken;
  }

  Future<String?> readRefreshToken() async {
    final tokens = await readTokens();
    return tokens?.refreshToken;
  }

  Future<void> saveTokens(AuthTokens tokens) async {
    await _storage.write(
      key: AppConstants.accessTokenKey,
      value: tokens.accessToken,
    );
    await _storage.write(
      key: AppConstants.tokenTypeKey,
      value: tokens.tokenType,
    );
    if (tokens.hasRefreshToken) {
      await _storage.write(
        key: AppConstants.refreshTokenKey,
        value: tokens.refreshToken!,
      );
    } else {
      await _storage.delete(AppConstants.refreshTokenKey);
    }
    if (tokens.expiresAt != null) {
      await _storage.write(
        key: AppConstants.tokenExpiryKey,
        value: tokens.expiresAt!.toUtc().toIso8601String(),
      );
    } else {
      await _storage.delete(AppConstants.tokenExpiryKey);
    }
  }

  Future<UserModel?> readCachedUser() async {
    final rawUser = await _storage.read(AppConstants.cachedUserKey);
    if (rawUser == null || rawUser.trim().isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(rawUser);
      if (decoded is Map<String, dynamic>) {
        return UserModel.fromJson(decoded);
      }
      await _storage.delete(AppConstants.cachedUserKey);
      return null;
    } on FormatException {
      await _storage.delete(AppConstants.cachedUserKey);
      return null;
    }
  }

  Future<void> saveCachedUser(UserModel user) async {
    await _storage.write(
      key: AppConstants.cachedUserKey,
      value: jsonEncode(user.toJson()),
    );
  }

  Future<void> clearSession() async {
    await Future.wait(<Future<void>>[
      _storage.delete(AppConstants.accessTokenKey),
      _storage.delete(AppConstants.refreshTokenKey),
      _storage.delete(AppConstants.tokenTypeKey),
      _storage.delete(AppConstants.tokenExpiryKey),
      _storage.delete(AppConstants.cachedUserKey),
    ]);
  }
}
