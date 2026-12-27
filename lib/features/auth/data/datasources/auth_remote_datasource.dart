import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/errors/error_mapper.dart';
import '../../../../core/network/auth_interceptor.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../shared/models/user_model.dart';
import '../models/auth_requests.dart';
import '../models/auth_session.dart';
import '../models/auth_tokens.dart';

/// Remote API datasource for authentication endpoints.
class AuthRemoteDataSource {
  AuthRemoteDataSource(this._dioClient);

  final DioClient _dioClient;

  Dio get _dio => _dioClient.dio;

  Future<AuthSession> login(LoginRequest request) async {
    _ensureConfigured();
    try {
      final response = await _dio.post<dynamic>(
        ApiEndpoints.login,
        data: request.toJson(),
        options: Options(
          extra: const <String, dynamic>{
            AuthInterceptor.skipAuthKey: true,
            AuthInterceptor.skipAuthRefreshKey: true,
          },
        ),
      );
      return AuthSession.fromJson(_requireJsonMap(response.data));
    } catch (error) {
      throw ErrorMapper.fromObject(error);
    }
  }

  Future<AuthSession> register(RegisterRequest request) async {
    _ensureConfigured();
    try {
      final response = await _dio.post<dynamic>(
        ApiEndpoints.register,
        data: request.toJson(),
        options: Options(
          extra: const <String, dynamic>{
            AuthInterceptor.skipAuthKey: true,
            AuthInterceptor.skipAuthRefreshKey: true,
          },
        ),
      );
      return AuthSession.fromJson(_requireJsonMap(response.data));
    } catch (error) {
      throw ErrorMapper.fromObject(error);
    }
  }

  Future<void> logout({String? refreshToken}) async {
    if (!_dioClient.config.isConfigured) return;
    try {
      await _dio.post<dynamic>(
        ApiEndpoints.logout,
        data: refreshToken != null
            ? <String, dynamic>{'refresh_token': refreshToken}
            : null,
        options: Options(
          extra: const <String, dynamic>{
            AuthInterceptor.skipAuthRefreshKey: true,
          },
        ),
      );
    } catch (error) {
      throw ErrorMapper.fromObject(error);
    }
  }

  Future<AuthTokens> refreshToken(RefreshTokenRequest request) async {
    _ensureConfigured();
    try {
      final response = await _dio.post<dynamic>(
        ApiEndpoints.refreshToken,
        data: request.toJson(),
        options: Options(
          extra: const <String, dynamic>{
            AuthInterceptor.skipAuthKey: true,
            AuthInterceptor.skipAuthRefreshKey: true,
          },
        ),
      );
      final parsed = AuthTokens.fromJson(_requireJsonMap(response.data));
      return parsed.hasRefreshToken
          ? parsed
          : parsed.copyWith(refreshToken: request.refreshToken);
    } catch (error) {
      throw ErrorMapper.fromObject(error);
    }
  }

  Future<UserModel> fetchCurrentUser() async {
    _ensureConfigured();
    try {
      final response = await _dio.get<dynamic>(ApiEndpoints.currentUser);
      final body = _requireJsonMap(response.data);
      final userJson = body['user'] is Map<String, dynamic>
          ? body['user'] as Map<String, dynamic>
          : (body['data'] is Map<String, dynamic>
              ? body['data'] as Map<String, dynamic>
              : body);
      return UserModel.fromJson(userJson);
    } catch (error) {
      throw ErrorMapper.fromObject(error);
    }
  }

  void _ensureConfigured() {
    if (!_dioClient.config.isConfigured) {
      throw const ConfigurationException(
        message: 'API_BASE_URL is not configured for this build.',
      );
    }
  }

  Map<String, dynamic> _requireJsonMap(dynamic data) {
    if (data is Map<String, dynamic>) {
      return data;
    }
    throw const ServerException(
      message: 'Unexpected response format from the server.',
    );
  }
}
