import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wsal/smart_features/smart_features.dart';

class MockSmartApiClient extends Mock implements SmartApiClient {}

class MockDocumentPickerService extends Mock implements DocumentPickerService {}

class MockPermissionGateway extends Mock implements SmartPermissionGateway {}

void main() {
  sqfliteFfiInit();

  setUpAll(() {
    registerFallbackValue(
      SmartUploadFile(
        fieldName: 'document',
        fileName: 'fallback.pdf',
        mimeType: 'application/pdf',
        bytes: Uint8List.fromList(const <int>[37, 80, 68, 70]),
      ),
    );
  });

  late AccessBridgeOfflineDatabase db;
  late OfflineStore store;
  late MockSmartApiClient apiClient;
  late OcrImportRepository repository;
  late MockDocumentPickerService pickerService;
  late MockPermissionGateway permissionGateway;

  setUp(() {
    db = AccessBridgeOfflineDatabase(
      factory: databaseFactoryFfiNoIsolate,
      customDatabasePath: inMemoryDatabasePath,
    );
    store = OfflineStore(database: db);
    apiClient = MockSmartApiClient();
    repository = OcrImportRepository(
      apiClient: apiClient,
      offlineStore: store,
    );
    pickerService = MockDocumentPickerService();
    permissionGateway = MockPermissionGateway();
  });

  tearDown(() async {
    await db.close();
  });

  group('OcrImportRepository — Gemini 6-endpoint review & safety gates', () {
    test(
      'rejects missing consent, unsupported MIME types, empty files, and oversized files',
      () async {
        final validPdf = PickedDocument(
          fileName: 'list.pdf',
          mimeType: 'application/pdf',
          source: DocumentPickSource.pdfFile,
          sizeBytes: 1024,
          bytes: Uint8List.fromList(const <int>[37, 80, 68, 70]),
        );
        await expectLater(
          repository.uploadAndExtract(validPdf, consentConfirmed: false),
          throwsA(isA<SmartValidationException>()),
        );

        final invalidMime = PickedDocument(
          fileName: 'malware.exe',
          mimeType: 'application/x-msdownload',
          source: DocumentPickSource.pdfFile,
          sizeBytes: 1024,
          bytes: Uint8List(10),
        );
        await expectLater(
          repository.uploadAndExtract(invalidMime, consentConfirmed: true),
          throwsA(isA<SmartValidationException>()),
        );

        final emptyFile = PickedDocument(
          fileName: 'empty.pdf',
          mimeType: 'application/pdf',
          source: DocumentPickSource.pdfFile,
          sizeBytes: 0,
          bytes: Uint8List(0),
        );
        await expectLater(
          repository.uploadAndExtract(emptyFile, consentConfirmed: true),
          throwsA(isA<SmartValidationException>()),
        );

        final hugeFile = PickedDocument(
          fileName: 'huge.png',
          mimeType: 'image/png',
          source: DocumentPickSource.galleryImage,
          sizeBytes: 25 * 1024 * 1024,
          bytes: Uint8List(10),
        );
        await expectLater(
          repository.uploadAndExtract(hugeFile, consentConfirmed: true),
          throwsA(isA<SmartValidationException>()),
        );
      },
    );

    test(
      'executes full Gemini extract -> PATCH edit -> duplicate gate -> approve & cancel workflow',
      () async {
        final pdfDoc = PickedDocument(
          fileName: 'arabic_aid_list.pdf',
          mimeType: 'application/pdf',
          source: DocumentPickSource.pdfFile,
          sizeBytes: 4096,
          bytes: Uint8List.fromList(const <int>[37, 80, 68, 70]),
        );

        when(
          () => apiClient.postMultipart(
            SmartEndpoints.ocrExtract,
            file: any(named: 'file'),
            fields: any(named: 'fields'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 201,
            data: <String, dynamic>{
              'job': <String, dynamic>{
                'job_id': 'job-gem-100',
                'status': 'pending_review',
                'document_type': 'scanned_arabic_document',
                'file_name': 'arabic_aid_list.pdf',
                'model_used': 'gemini-2.5-flash',
                'source_page': 1,
                'field_confidence': <String, double>{'full_name': 0.94},
                'missing_fields': <String>['phone_number'],
                'ambiguous_fields': <String>['shelter'],
                'extraction_warnings': <String>['Slight scan skew on page 1.'],
              },
              'extracted_records': <Map<String, dynamic>>[
                <String, dynamic>{
                  'record_id': 'rec-1',
                  'job_id': 'job-gem-100',
                  'source_page': 1,
                  'source_row': 1,
                  'fields': <String, dynamic>{
                    'full_name': 'أحمد محمود العبدالله',
                    'beneficiary_reference': 'BEN-900',
                    'family_size': 6,
                    'shelter': 'مركز الشاطئ',
                    'phone_number': null,
                    'aid_category': 'food_parcel',
                    'aid_delivery_date': '2026-12-22',
                  },
                  'field_confidence': <String, double>{
                    'full_name': 0.94,
                    'shelter': 0.62,
                  },
                  'missing_fields': <String>['phone_number'],
                  'ambiguous_fields': <String>['shelter'],
                  'extraction_warnings': <String>['Check shelter name spelling.'],
                  'verification_state': 'unverified_model_output',
                  'verified_fields': <String>[],
                  'duplicate_warnings': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'warning_id': 'dup-aid-1',
                      'reason': 'potential_duplicate_aid',
                      'existing_record_id': 'ab-42',
                      'existing_display_name': 'أحمد العبدالله',
                      'existing_aid_category': 'food_parcel',
                      'matched_fields': <String>[
                        'full_name',
                        'aid_category',
                      ],
                      'match_score': 0.92,
                      'summary': 'Potential duplicate food parcel within 14 days.',
                      'auto_merge_allowed': false,
                    },
                  ],
                },
              ],
            },
          ),
        );

        final job = await repository.uploadAndExtract(
          pdfDoc,
          consentConfirmed: true,
          documentHint: 'scanned_arabic_document',
        );

        expect(job.jobId, 'job-gem-100');
        expect(job.autoImported, isFalse);
        expect(job.documentType, OcrDocumentType.scannedArabicDocument);
        expect(job.records.single.fields.fullName, 'أحمد محمود العبدالله');
        expect(job.records.single.fields.phoneNumber, isNull);
        expect(job.records.single.confidenceIsVerifiedFact, isFalse);
        expect(job.allDuplicateWarnings, hasLength(1));

        // PATCH record edit
        when(
          () => apiClient.patch(
            SmartEndpoints.ocrJobRecord('job-gem-100', 'rec-1'),
            body: any(named: 'body'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 200,
            data: <String, dynamic>{
              'record_id': 'rec-1',
              'job_id': 'job-gem-100',
              'source_page': 1,
              'source_row': 1,
              'fields': <String, dynamic>{
                'full_name': 'أحمد محمود العبدالله',
                'beneficiary_reference': 'BEN-900',
                'family_size': 6,
                'shelter': 'مركز إيواء الشاطئ',
                'phone_number': '+970599123456',
              },
              'field_confidence': <String, double>{'full_name': 0.94},
              'missing_fields': <String>[],
              'ambiguous_fields': <String>[],
              'extraction_warnings': <String>[],
              'verification_state': 'human_verified',
              'verified_fields': <String>['shelter', 'phone_number'],
              'duplicate_warnings': <Map<String, dynamic>>[],
            },
          ),
        );

        final patched = await repository.updateExtractedRecord(
          jobId: 'job-gem-100',
          recordId: 'rec-1',
          fields: const <String, dynamic>{
            'shelter': 'مركز إيواء الشاطئ',
            'phone_number': '+970599123456',
          },
        );
        expect(patched.verificationState, OcrRecordVerificationState.humanVerified);

        // Must block unapproved import
        await expectLater(
          repository.approveJobImport(
            job: job,
            humanApproved: false,
            duplicateWarningsAcknowledged: true,
          ),
          throwsA(isA<SmartValidationException>()),
        );

        // Must block unacknowledged duplicate warnings
        await expectLater(
          repository.approveJobImport(
            job: job,
            humanApproved: true,
            duplicateWarningsAcknowledged: false,
          ),
          throwsA(isA<SmartValidationException>()),
        );

        // Approved with duplicate acknowledgement succeeds
        when(
          () => apiClient.post(
            SmartEndpoints.ocrJobApprove('job-gem-100'),
            body: any(named: 'body'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 200,
            data: <String, dynamic>{
              'job_id': 'job-gem-100',
              'status': 'approved',
              'imported_count': 1,
              'imported_record_ids': <String>['ab-999'],
              'skipped_record_ids': <String>[],
              'document_purged': true,
            },
          ),
        );

        final approval = await repository.approveJobImport(
          job: job,
          humanApproved: true,
          duplicateWarningsAcknowledged: true,
        );
        expect(approval.importedCount, 1);
        expect(approval.autoMergedCount, 0);
        expect(approval.documentPurged, isTrue);

        // Cancel endpoint
        when(
          () => apiClient.post(
            SmartEndpoints.ocrJobCancel('job-gem-101'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 200,
            data: <String, dynamic>{
              'job_id': 'job-gem-101',
              'status': 'cancelled',
              'document_purged': true,
            },
          ),
        );
        final cancelled = await repository.cancelJob('job-gem-101');
        expect(cancelled.status, OcrJobStatus.cancelled);
        expect(cancelled.documentPurged, isTrue);
      },
    );

    test(
      'throws SmartInvalidResponseException on malformed backend Gemini JSON',
      () async {
        final doc = PickedDocument(
          fileName: 'form.jpg',
          mimeType: 'image/jpeg',
          source: DocumentPickSource.cameraCapture,
          sizeBytes: 512,
          bytes: Uint8List.fromList(const <int>[255, 216, 255]),
        );
        when(
          () => apiClient.postMultipart(
            SmartEndpoints.ocrExtract,
            file: any(named: 'file'),
            fields: any(named: 'fields'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 200,
            data: 'corrupted-not-json',
          ),
        );

        await expectLater(
          repository.uploadAndExtract(doc, consentConfirmed: true),
          throwsA(isA<SmartInvalidResponseException>()),
        );
      },
    );
  });

  group('Permission handling & OcrImportScreen UI', () {
    test(
      'DeviceDocumentPickerService throws SmartPermissionException when camera permission denied',
      () async {
        when(() => permissionGateway.requestCameraPermission()).thenAnswer(
          (_) async => SmartPermissionState.permanentlyDenied,
        );
        final devicePicker = DeviceDocumentPickerService(
          permissionGateway: permissionGateway,
        );

        await expectLater(
          devicePicker.captureImageFromCamera(),
          throwsA(
            isA<SmartPermissionException>().having(
              (e) => e.isPermanentlyDenied,
              'isPermanentlyDenied',
              isTrue,
            ),
          ),
        );
      },
    );

    testWidgets(
      'OcrImportScreen enforces consent, shows failure retry state, and handles camera permission settings',
      (tester) async {
        when(() => pickerService.captureImageFromCamera()).thenThrow(
          const SmartPermissionException(
            message: 'Camera permission is required for OCR capture.',
            isPermanentlyDenied: true,
          ),
        );
        when(() => pickerService.pickPdfDocument()).thenAnswer(
          (_) async => PickedDocument(
            fileName: 'shelter_table.pdf',
            mimeType: 'application/pdf',
            source: DocumentPickSource.pdfFile,
            sizeBytes: 2048,
            bytes: Uint8List.fromList(const <int>[37, 80, 68, 70]),
          ),
        );
        when(() => permissionGateway.openDeviceSettings()).thenAnswer(
          (_) async => true,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              documentPickerServiceProvider.overrideWithValue(pickerService),
              ocrImportRepositoryProvider.overrideWithValue(repository),
              smartPermissionGatewayProvider.overrideWithValue(
                permissionGateway,
              ),
            ],
            child: const MaterialApp(home: OcrImportScreen()),
          ),
        );

        // Camera permission denied -> shows Open App Settings
        await tester.tap(find.byKey(const Key('ocr_pick_camera_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('ocr_error_banner')), findsOneWidget);
        expect(find.text('Open App Settings'), findsOneWidget);

        await tester.tap(find.text('Open App Settings'));
        await tester.pump();
        verify(() => permissionGateway.openDeviceSettings()).called(1);

        // Pick PDF -> Upload button disabled until consent checked
        await tester.tap(find.byKey(const Key('ocr_pick_pdf_button')));
        await tester.pumpAndSettle();

        final uploadDisabled = tester.widget<FilledButton>(
          find.byKey(const Key('ocr_upload_button')),
        );
        expect(uploadDisabled.onPressed, isNull);

        await tester.tap(find.byKey(const Key('ocr_ai_consent_checkbox')));
        await tester.pumpAndSettle();

        // Simulate Gemini 429 rate-limit failure -> retry button appears
        when(
          () => apiClient.postMultipart(
            SmartEndpoints.ocrExtract,
            file: any(named: 'file'),
            fields: any(named: 'fields'),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenThrow(
          const SmartServiceUnavailableException(
            message: 'Gemini API rate limit reached.',
            statusCode: 429,
          ),
        );

        await tester.tap(find.byKey(const Key('ocr_upload_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('ocr_error_banner')), findsOneWidget);
        expect(find.byKey(const Key('ocr_retry_button')), findsOneWidget);
      },
    );
  });
}
