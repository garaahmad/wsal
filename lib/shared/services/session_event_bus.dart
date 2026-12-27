import 'dart:async';

/// Events emitted by networking/security infrastructure to notify app-level state.
sealed class SessionEvent {
  const SessionEvent();
}

/// Emitted when backend authentication fails and token refresh cannot recover.
final class SessionExpiredEvent extends SessionEvent {
  const SessionExpiredEvent({this.reason});

  final String? reason;
}

/// Emitted when the backend denies an action with HTTP 403 Forbidden.
final class AccessForbiddenEvent extends SessionEvent {
  const AccessForbiddenEvent({this.message});

  final String? message;
}

/// Decoupled event bus connecting network interceptors to authentication state.
class SessionEventBus {
  SessionEventBus() : _controller = StreamController<SessionEvent>.broadcast();

  final StreamController<SessionEvent> _controller;

  Stream<SessionEvent> get stream => _controller.stream;

  void emit(SessionEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  Future<void> dispose() async {
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }
}
