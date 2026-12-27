/// Immutable representation of OAuth/JWT authentication tokens.
class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    this.refreshToken,
    this.tokenType = 'Bearer',
    this.expiresAt,
  });

  final String accessToken;
  final String? refreshToken;
  final String tokenType;
  final DateTime? expiresAt;

  bool get hasRefreshToken =>
      refreshToken != null && refreshToken!.trim().isNotEmpty;

  String get authorizationHeader => '$tokenType $accessToken';

  /// Returns true when [expiresAt] is known and within [clockSkew] of now.
  bool isExpired({
    DateTime? now,
    Duration clockSkew = const Duration(seconds: 30),
  }) {
    final expiry = expiresAt;
    if (expiry == null) return false;
    final reference = (now ?? DateTime.now().toUtc()).add(clockSkew);
    return !expiry.isAfter(reference);
  }

  factory AuthTokens.fromJson(Map<String, dynamic> json) {
    final source = _unwrapTokensContainer(json);
    final rawAccess = source['access_token'] ??
        source['accessToken'] ??
        source['token'];

    if (rawAccess is! String || rawAccess.trim().isEmpty) {
      throw const FormatException('Token payload missing access_token.');
    }

    final rawRefresh = source['refresh_token'] ?? source['refreshToken'];
    final rawType = source['token_type'] ?? source['tokenType'];
    final expiresAt = _parseExpiry(source);

    return AuthTokens(
      accessToken: rawAccess.trim(),
      refreshToken:
          rawRefresh is String && rawRefresh.trim().isNotEmpty
              ? rawRefresh.trim()
              : null,
      tokenType: (rawType is String && rawType.trim().isNotEmpty)
          ? rawType.trim()
          : 'Bearer',
      expiresAt: expiresAt,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'access_token': accessToken,
      if (refreshToken != null) 'refresh_token': refreshToken,
      'token_type': tokenType,
      if (expiresAt != null) 'expires_at': expiresAt!.toUtc().toIso8601String(),
    };
  }

  AuthTokens copyWith({
    String? accessToken,
    String? refreshToken,
    String? tokenType,
    DateTime? expiresAt,
  }) {
    return AuthTokens(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      tokenType: tokenType ?? this.tokenType,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  static Map<String, dynamic> _unwrapTokensContainer(
    Map<String, dynamic> json,
  ) {
    final nested = json['tokens'];
    if (nested is Map<String, dynamic>) {
      return nested;
    }
    final data = json['data'];
    if (data is Map<String, dynamic> &&
        (data.containsKey('access_token') ||
            data.containsKey('accessToken') ||
            data.containsKey('token'))) {
      return data;
    }
    return json;
  }

  static DateTime? _parseExpiry(Map<String, dynamic> json) {
    final rawExpiresAt = json['expires_at'] ?? json['expiresAt'];
    if (rawExpiresAt is String) {
      return DateTime.tryParse(rawExpiresAt)?.toUtc();
    }
    if (rawExpiresAt is int) {
      return DateTime.fromMillisecondsSinceEpoch(
        rawExpiresAt > 1000000000000 ? rawExpiresAt : rawExpiresAt * 1000,
        isUtc: true,
      );
    }

    final rawExpiresIn = json['expires_in'] ?? json['expiresIn'];
    if (rawExpiresIn is int && rawExpiresIn > 0) {
      return DateTime.now().toUtc().add(Duration(seconds: rawExpiresIn));
    }
    if (rawExpiresIn is String) {
      final parsedSeconds = int.tryParse(rawExpiresIn);
      if (parsedSeconds != null && parsedSeconds > 0) {
        return DateTime.now().toUtc().add(Duration(seconds: parsedSeconds));
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AuthTokens &&
            runtimeType == other.runtimeType &&
            accessToken == other.accessToken &&
            refreshToken == other.refreshToken &&
            tokenType == other.tokenType &&
            expiresAt == other.expiresAt;
  }

  @override
  int get hashCode =>
      Object.hash(accessToken, refreshToken, tokenType, expiresAt);
}
