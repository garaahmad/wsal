import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/errors/error_mapper.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/models/user_role.dart';
import '../../../../shared/providers/app_providers.dart';
import '../../../../shared/services/session_event_bus.dart';
import '../../data/models/auth_requests.dart';

enum AuthStatus {
  initial,
  unauthenticated,
  authenticated,
}

/// Immutable state representing the active authentication session.
class AuthState {
  const AuthState({
    this.status = AuthStatus.initial,
    this.user,
    this.isSubmitting = false,
    this.errorMessage,
    this.sessionExpired = false,
  });

  final AuthStatus status;
  final UserModel? user;
  final bool isSubmitting;
  final String? errorMessage;
  final bool sessionExpired;

  bool get isBootstrapping => status == AuthStatus.initial;
  bool get isAuthenticated =>
      status == AuthStatus.authenticated && user != null;
  UserRole? get role => user?.role;

  AuthState copyWith({
    AuthStatus? status,
    UserModel? user,
    bool clearUser = false,
    bool? isSubmitting,
    String? errorMessage,
    bool clearError = false,
    bool? sessionExpired,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      sessionExpired: sessionExpired ?? this.sessionExpired,
    );
  }
}

/// Manages authentication workflows, session hydration, and session-expiry reactions.
class AuthController extends Notifier<AuthState> {
  StreamSubscription<SessionEvent>? _eventSubscription;
  bool _bootstrapped = false;

  @override
  AuthState build() {
    final eventBus = ref.watch(sessionEventBusProvider);
    _eventSubscription?.cancel();
    _eventSubscription = eventBus.stream.listen(_onSessionEvent);
    ref.onDispose(() {
      _eventSubscription?.cancel();
      _eventSubscription = null;
    });
    return const AuthState();
  }

  void _onSessionEvent(SessionEvent event) {
    if (event is SessionExpiredEvent) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        errorMessage: event.reason,
        sessionExpired: true,
      );
    }
  }

  /// Restores any persisted encrypted session during splash startup.
  Future<void> bootstrapSession({bool force = false}) async {
    if (_bootstrapped && !force) return;
    _bootstrapped = true;

    try {
      final session = await ref.read(authRepositoryProvider).restoreSession();
      if (session != null) {
        state = AuthState(
          status: AuthStatus.authenticated,
          user: session.user,
        );
      } else {
        state = const AuthState(status: AuthStatus.unauthenticated);
      }
    } catch (_) {
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(
      isSubmitting: true,
      clearError: true,
      sessionExpired: false,
    );

    try {
      final session = await ref.read(authRepositoryProvider).login(
            LoginRequest(email: email, password: password),
          );
      state = AuthState(
        status: AuthStatus.authenticated,
        user: session.user,
      );
      return true;
    } on AppException catch (error) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        clearUser: true,
        isSubmitting: false,
        errorMessage: error.message,
      );
      return false;
    } catch (error) {
      final mapped = ErrorMapper.fromObject(error);
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        clearUser: true,
        isSubmitting: false,
        errorMessage: mapped.message,
      );
      return false;
    }
  }

  Future<bool> register({
    required String fullName,
    required String email,
    required String password,
    required UserRole requestedRole,
    String? phone,
  }) async {
    state = state.copyWith(
      isSubmitting: true,
      clearError: true,
      sessionExpired: false,
    );

    try {
      final session = await ref.read(authRepositoryProvider).register(
            RegisterRequest(
              fullName: fullName,
              email: email,
              password: password,
              requestedRole: requestedRole,
              phone: phone,
            ),
          );
      state = AuthState(
        status: AuthStatus.authenticated,
        user: session.user,
      );
      return true;
    } on AppException catch (error) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        clearUser: true,
        isSubmitting: false,
        errorMessage: error.message,
      );
      return false;
    } catch (error) {
      final mapped = ErrorMapper.fromObject(error);
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        clearUser: true,
        isSubmitting: false,
        errorMessage: mapped.message,
      );
      return false;
    }
  }

  Future<void> logout() async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      await ref.read(authRepositoryProvider).logout();
    } finally {
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  void clearError() {
    if (state.errorMessage != null || state.sessionExpired) {
      state = state.copyWith(clearError: true, sessionExpired: false);
    }
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
