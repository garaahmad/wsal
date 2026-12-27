import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:wsal/smart_features/smart_features.dart';

class MockSmartApiClient extends Mock implements SmartApiClient {}

class MockPermissionGateway extends Mock implements SmartPermissionGateway {}

void main() {
  late MockSmartApiClient apiClient;
  late MockPermissionGateway permissionGateway;
  late QrSecurityRepository repository;
  late DateTime now;

  setUp(() {
    now = DateTime.utc(2026, 12, 27, 14, 0, 0);
    apiClient = MockSmartApiClient();
    permissionGateway = MockPermissionGateway();
    repository = QrSecurityRepository(
      apiClient: apiClient,
      permissionGateway: permissionGateway,
      clock: () => now,
    );
  });

  group('QR Security Policy & Backend Verification', () {
    test('blocks any QR payload containing sensitive personal information (PII)', () async {
      const piiSamples = <String>[
        '{"full_name":"Ahmad Ali","national_id":"401234567"}',
        '401234567',
        '+970599123456',
        'beneficiary@example.org',
        'أحمد علي مركز الشاطئ',
      ];

      for (final sample in piiSamples) {
        expect(QrTokenPolicy.isSafeOpaqueToken(sample), isFalse);
        final result = await repository.verifyScannedContent(sample);
        expect(
          result.status,
          QrVerificationStatus.rejectedUnsafePayload,
          reason: 'Should reject PII sample: $sample',
        );
      }

      verifyNever(
        () => apiClient.post(
          SmartEndpoints.qrVerify,
          body: any(named: 'body'),
        ),
      );
    });

    test('handles valid, invalid, expired, and revoked backend QR verification responses', () async {
      const token = 'abqr_v1.opaque_token_987654321';

      // Valid token
      when(
        () => apiClient.post(
          SmartEndpoints.qrVerify,
          body: <String, dynamic>{'token': token},
        ),
      ).thenAnswer(
        (_) async => const SmartApiResponse(
          statusCode: 200,
          data: <String, dynamic>{
            'status': 'valid',
            'verification_id': 'ver-1',
            'entitlement_reference': 'PASS-2026-88',
            'service_point_name': 'North Clinic',
            'expires_at': '2026-12-27T15:00:00Z',
          },
        ),
      );
      final valid = await repository.verifyScannedContent(token);
      expect(valid.status, QrVerificationStatus.valid);
      expect(valid.entitlementReference, 'PASS-2026-88');

      // Defensive client expiry detection even if backend says valid with past timestamp
      when(
        () => apiClient.post(
          SmartEndpoints.qrVerify,
          body: <String, dynamic>{'token': token},
        ),
      ).thenAnswer(
        (_) async => const SmartApiResponse(
          statusCode: 200,
          data: <String, dynamic>{
            'status': 'valid',
            'expires_at': '2026-12-27T13:00:00Z',
          },
        ),
      );
      final expired = await repository.verifyScannedContent(token);
      expect(expired.status, QrVerificationStatus.expired);

      // Invalid malformed short token rejected locally before network
      final malformed = await repository.verifyScannedContent('short');
      expect(malformed.status, QrVerificationStatus.invalid);

      // Backend 422 expired error mapped to expired status
      when(
        () => apiClient.post(
          SmartEndpoints.qrVerify,
          body: <String, dynamic>{'token': token},
        ),
      ).thenThrow(
        const SmartValidationException(message: 'Token has expired.'),
      );
      final backendExpired = await repository.verifyScannedContent(token);
      expect(backendExpired.status, QrVerificationStatus.expired);
    });

    test('rejects backend issued display token if it leaks PII', () async {
      when(
        () => apiClient.post(
          SmartEndpoints.qrIssueToken,
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => const SmartApiResponse(
          statusCode: 200,
          data: <String, dynamic>{
            'token': '{"national_id":"401234567"}',
            'expires_at': '2026-12-27T15:00:00Z',
          },
        ),
      );

      await expectLater(
        repository.fetchDisplayToken(),
        throwsA(isA<SmartSecurityPolicyException>()),
      );
    });
  });

  group('QR Widgets & Camera Permission Handling', () {
    testWidgets('SecureQrMatrixWidget blocks PII and renders valid opaque token', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SecureQrMatrixWidget(
              opaqueToken: '{"phone":"0599123456","name":"Test"}',
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('qr_blocked_pii_placeholder')), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SecureQrMatrixWidget(
              opaqueToken: 'abqr_v1.validOpaqueToken_2026_XYZ',
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('secure_qr_matrix')), findsOneWidget);
    });

    testWidgets(
      'QrSecurityScreen handles camera permission denial and verifies scanned token when granted',
      (tester) async {
        when(() => permissionGateway.checkCameraPermission()).thenAnswer(
          (_) async => SmartPermissionState.denied,
        );
        when(() => permissionGateway.requestCameraPermission()).thenAnswer(
          (_) async => SmartPermissionState.permanentlyDenied,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              qrSecurityRepositoryProvider.overrideWithValue(repository),
              smartPermissionGatewayProvider.overrideWithValue(
                permissionGateway,
              ),
            ],
            child: MaterialApp(
              home: QrSecurityScreen(
                scannerBuilder: (context, onDetect) => ElevatedButton(
                  key: const Key('simulate_scan_button'),
                  onPressed: () =>
                      onDetect('abqr_v1.scanned_valid_token_2026'),
                  child: const Text('Simulate Scan'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('qr_start_camera_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('qr_permission_denied_card')), findsOneWidget);
        expect(find.text('Open Settings'), findsOneWidget);

        // Now grant camera permission and simulate QR scan
        when(() => permissionGateway.requestCameraPermission()).thenAnswer(
          (_) async => SmartPermissionState.granted,
        );
        when(
          () => apiClient.post(
            SmartEndpoints.qrVerify,
            body: <String, dynamic>{
              'token': 'abqr_v1.scanned_valid_token_2026',
            },
          ),
        ).thenAnswer(
          (_) async => const SmartApiResponse(
            statusCode: 200,
            data: <String, dynamic>{
              'status': 'valid',
              'entitlement_reference': 'AID-PASS-707',
              'expires_at': '2026-12-27T16:00:00Z',
            },
          ),
        );

        await tester.tap(find.text('Retry Permission'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('simulate_scan_button')), findsOneWidget);
        await tester.tap(find.byKey(const Key('simulate_scan_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('qr_verification_result_card')),
          findsOneWidget,
        );
        expect(find.textContaining('AID-PASS-707'), findsOneWidget);
      },
    );
  });
}
