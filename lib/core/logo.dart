import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../data/logo_asset.dart';
import 'theme.dart';

/// Logo resmi Yayasan Darul Fiqhi Abadi (PNG base64, lihat lib/data/logo_asset.dart).
/// Dipakai di Splash, Login, Drawer, Dashboard, Tentang Aplikasi, dan kop PDF.
/// Logo aplikasi YaFi yang baru masih menunggu pilihan user (v3) — bila sudah
/// dipilih, logo aplikasi diganti di sini tanpa mengubah logo yayasan ini.
/// Bila data logo rusak (tidak pernah terjadi bila base64 utuh), tampilkan
/// logo gambar generik lama sebagai fallback.
class YayasanLogo extends StatelessWidget {
  final double size;
  const YayasanLogo({super.key, this.size = 96});

  static Uint8List? _bytes;
  static bool _tried = false;

  static Uint8List? get _logoBytes {
    if (!_tried) {
      _tried = true;
      _bytes = yayasanLogoBytes;
    }
    return _bytes;
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _logoBytes;
    if (bytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size / 2),
        child: Image.memory(bytes, width: size, height: size, fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => _FallbackLogo(size: size)),
      );
    }
    return _FallbackLogo(size: size);
  }
}

class _FallbackLogo extends StatelessWidget {
  final double size;
  const _FallbackLogo({required this.size});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _LogoPainter()),
      );
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Figur orang (kepala + badan) — biru navy.
    final head = Paint()..color = AppColors.primary;
    canvas.drawCircle(Offset(w * .5, h * .20), w * .085, head);
    final body = Paint()..color = AppColors.primary;
    final bodyPath = Path()
      ..moveTo(w * .5, h * .28)
      ..quadraticBezierTo(w * .34, h * .34, w * .30, h * .48)
      ..quadraticBezierTo(w * .42, h * .42, w * .5, h * .44)
      ..quadraticBezierTo(w * .58, h * .42, w * .70, h * .48)
      ..quadraticBezierTo(w * .66, h * .34, w * .5, h * .28)
      ..close();
    canvas.drawPath(bodyPath, body);
    // Buku terbuka — sayap kiri hijau, kanan biru-teal.
    final left = Paint()..color = AppColors.teal;
    final leftPath = Path()
      ..moveTo(w * .5, h * .46)
      ..quadraticBezierTo(w * .30, h * .40, w * .10, h * .52)
      ..quadraticBezierTo(w * .16, h * .72, w * .30, h * .78)
      ..quadraticBezierTo(w * .40, h * .74, w * .5, h * .68)
      ..close();
    canvas.drawPath(leftPath, left);
    final right = Paint()..color = AppColors.primary;
    final rightPath = Path()
      ..moveTo(w * .5, h * .46)
      ..quadraticBezierTo(w * .70, h * .40, w * .90, h * .52)
      ..quadraticBezierTo(w * .84, h * .72, w * .70, h * .78)
      ..quadraticBezierTo(w * .60, h * .74, w * .5, h * .68)
      ..close();
    canvas.drawPath(rightPath, right);
    // Garis tengah buku.
    final spine = Paint()
      ..color = Colors.white
      ..strokeWidth = w * .02
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(w * .5, h * .46), Offset(w * .5, h * .70), spine);
    // Daun bawah hijau muda.
    final leaf = Paint()..color = AppColors.lightGreen;
    final leafPath = Path()
      ..moveTo(w * .5, h * .72)
      ..quadraticBezierTo(w * .30, h * .80, w * .16, h * .86)
      ..quadraticBezierTo(w * .36, h * .94, w * .5, h * .88)
      ..quadraticBezierTo(w * .64, h * .94, w * .84, h * .86)
      ..quadraticBezierTo(w * .70, h * .80, w * .5, h * .72)
      ..close();
    canvas.drawPath(leafPath, leaf);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
