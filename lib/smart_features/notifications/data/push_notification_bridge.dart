/// Conditional push notification bridge.
///
/// POLICY: Push notifications (e.g. Firebase Cloud Messaging) are integrated
/// ONLY when platform credentials (`google-services.json`) and backend push
/// infrastructure are configured. When absent, [DisabledPushNotificationBridge]
/// keeps the app 100% functional using backend-polled in-app notifications.
abstract interface class PushNotificationBridge {
  bool get isInfrastructureConfigured;
  String get statusDescription;
  Future<String?> requestDeviceToken();
}

/// Default safe bridge used when no push credentials exist in the repository.
class DisabledPushNotificationBridge implements PushNotificationBridge {
  const DisabledPushNotificationBridge({
    this.reason =
        'Push notifications are disabled because no FCM/push credentials exist in this build. In-app notifications remain active.',
  });

  final String reason;

  @override
  bool get isInfrastructureConfigured => false;

  @override
  String get statusDescription => reason;

  @override
  Future<String?> requestDeviceToken() async => null;
}
