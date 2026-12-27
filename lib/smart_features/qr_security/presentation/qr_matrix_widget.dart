import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../models/qr_models.dart';

/// Standards-compliant QR code renderer using `package:qr`.
///
/// Enforces [QrTokenPolicy.isSafeOpaqueToken] before painting so sensitive
/// personal information can NEVER be visually rendered inside a QR code.
class SecureQrMatrixWidget extends StatelessWidget {
  const SecureQrMatrixWidget({
    super.key,
    required this.opaqueToken,
    this.size = 220,
    this.foregroundColor = Colors.black,
    this.backgroundColor = Colors.white,
  });

  final String opaqueToken;
  final double size;
  final Color foregroundColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    if (!QrTokenPolicy.isSafeOpaqueToken(opaqueToken)) {
      return Container(
        key: const Key('qr_blocked_pii_placeholder'),
        width: size,
        height: size,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          'Blocked: QR contents must be an opaque token with zero PII.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onErrorContainer,
          ),
        ),
      );
    }

    final qrCode = QrCode.fromData(
      data: opaqueToken,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qrCode);

    return Container(
      key: const Key('secure_qr_matrix'),
      width: size,
      height: size,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black12),
      ),
      child: CustomPaint(
        painter: _QrMatrixPainter(
          qrImage: qrImage,
          foregroundColor: foregroundColor,
        ),
      ),
    );
  }
}

class _QrMatrixPainter extends CustomPainter {
  const _QrMatrixPainter({
    required this.qrImage,
    required this.foregroundColor,
  });

  final QrImage qrImage;
  final Color foregroundColor;

  @override
  void paint(Canvas canvas, Size size) {
    final count = qrImage.moduleCount;
    if (count <= 0) return;

    final moduleSize = size.shortestSide / count;
    final paint = Paint()
      ..color = foregroundColor
      ..style = PaintingStyle.fill;

    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (qrImage.isDark(row, col)) {
          canvas.drawRect(
            Rect.fromLTWH(
              col * moduleSize,
              row * moduleSize,
              moduleSize,
              moduleSize,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrMatrixPainter oldDelegate) {
    return oldDelegate.qrImage != qrImage ||
        oldDelegate.foregroundColor != foregroundColor;
  }
}
