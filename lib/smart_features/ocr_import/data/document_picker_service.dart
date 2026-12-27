import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../core/contracts/smart_exceptions.dart';
import '../../core/contracts/smart_permissions.dart';
import '../models/ocr_document_models.dart';

/// Injectable document acquisition service supporting gallery images, PDFs,
/// and live camera capture with explicit Android runtime permission checks.
abstract interface class DocumentPickerService {
  Future<PickedDocument?> pickImageFromGallery();
  Future<PickedDocument?> captureImageFromCamera();
  Future<PickedDocument?> pickPdfDocument();
}

/// Production Android implementation backed by `image_picker`, `file_picker`,
/// and [SmartPermissionGateway].
class DeviceDocumentPickerService implements DocumentPickerService {
  DeviceDocumentPickerService({
    required this._permissionGateway,
    ImagePicker? imagePicker,
  }) : _imagePicker = imagePicker ?? ImagePicker();

  final SmartPermissionGateway _permissionGateway;
  final ImagePicker _imagePicker;

  @override
  Future<PickedDocument?> pickImageFromGallery() async {
    final permission = await _permissionGateway.requestMediaPermission();
    if (permission != SmartPermissionState.granted) {
      throw SmartPermissionException(
        message:
            'Media access permission is required to select images for OCR import.',
        isPermanentlyDenied:
            permission == SmartPermissionState.permanentlyDenied,
      );
    }

    final file = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (file == null) return null;
    final length = await file.length();
    return PickedDocument(
      fileName: p.basename(file.path),
      mimeType: _mimeTypeFromPath(file.path),
      source: DocumentPickSource.galleryImage,
      sizeBytes: length,
      filePath: file.path,
    );
  }

  @override
  Future<PickedDocument?> captureImageFromCamera() async {
    final permission = await _permissionGateway.requestCameraPermission();
    if (permission != SmartPermissionState.granted) {
      throw SmartPermissionException(
        message: 'Camera permission is required to capture documents for OCR.',
        isPermanentlyDenied:
            permission == SmartPermissionState.permanentlyDenied,
      );
    }

    final file = await _imagePicker.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
    );
    if (file == null) return null;
    final length = await file.length();
    return PickedDocument(
      fileName: p.basename(file.path),
      mimeType: _mimeTypeFromPath(file.path),
      source: DocumentPickSource.cameraCapture,
      sizeBytes: length,
      filePath: file.path,
    );
  }

  @override
  Future<PickedDocument?> pickPdfDocument() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const <String>['pdf'],
    );
    if (picked == null) return null;

    final path = picked.path;
    final bytes = path == null ? await picked.readAsBytes() : null;
    final length =
        picked.lengthSync() ??
        await picked.length() ??
        bytes?.length ??
        (path != null && File(path).existsSync()
            ? File(path).lengthSync()
            : 0);

    return PickedDocument(
      fileName: picked.name,
      mimeType: 'application/pdf',
      source: DocumentPickSource.pdfFile,
      sizeBytes: length,
      filePath: path,
      bytes: bytes,
    );
  }

  String _mimeTypeFromPath(String filePath) {
    final ext = p.extension(filePath).toLowerCase();
    return switch (ext) {
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      '.pdf' => 'application/pdf',
      _ => 'image/jpeg',
    };
  }
}
