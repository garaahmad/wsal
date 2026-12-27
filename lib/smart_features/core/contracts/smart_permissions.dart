import 'package:permission_handler/permission_handler.dart';

/// Platform-agnostic permission state for Android smart features.
enum SmartPermissionState {
  granted,
  denied,
  permanentlyDenied,
  restricted,
}

/// Injectable Android permission gateway for Camera and Media/Document access.
///
/// Decouples feature controllers and tests from `permission_handler` platform
/// channels while still enforcing real Android runtime permissions on device.
abstract interface class SmartPermissionGateway {
  Future<SmartPermissionState> checkCameraPermission();
  Future<SmartPermissionState> requestCameraPermission();
  Future<SmartPermissionState> requestMediaPermission();
  Future<bool> openDeviceSettings();
}

/// Production Android implementation backed by `permission_handler`.
class DevicePermissionGateway implements SmartPermissionGateway {
  const DevicePermissionGateway();

  @override
  Future<SmartPermissionState> checkCameraPermission() async {
    return _mapStatus(await Permission.camera.status);
  }

  @override
  Future<SmartPermissionState> requestCameraPermission() async {
    return _mapStatus(await Permission.camera.request());
  }

  @override
  Future<SmartPermissionState> requestMediaPermission() async {
    final photos = await Permission.photos.request();
    if (photos.isGranted || photos.isLimited) {
      return SmartPermissionState.granted;
    }
    final storage = await Permission.storage.request();
    return _mapStatus(storage);
  }

  @override
  Future<bool> openDeviceSettings() => openAppSettings();

  SmartPermissionState _mapStatus(PermissionStatus status) {
    if (status.isGranted || status.isLimited) {
      return SmartPermissionState.granted;
    }
    if (status.isPermanentlyDenied) {
      return SmartPermissionState.permanentlyDenied;
    }
    if (status.isRestricted) {
      return SmartPermissionState.restricted;
    }
    return SmartPermissionState.denied;
  }
}
