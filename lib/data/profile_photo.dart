import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Foto profil pengguna — LOKAL SAJA (v1.3.3, diminta user 2026-12-10:
/// Siti Masruha / Bendahara ingin fotonya tampil, bukan inisial "SM").
/// Foto TIDAK disinkronkan ke Supabase — seperti PIN/kata sandi, ia
/// tinggal di HP: file disalin ke direktori dokumen aplikasi
/// (`profile_photos/<userId>.<ekstensi>`), dan path-nya disimpan di kolom
/// `users.photo_path` (DB v8). Tabel `users` memang tidak ikut sinkron
/// (lihat lib/data/supabase_sync.dart), jadi foto tidak pernah keluar
/// dari HP. Foto milik tiap pengguna (per userId), bukan satu foto global.
/// Bila file foto hilang/rusak, avatar kembali ke inisial nama.
class ProfilePhoto {
  /// Nama subdirektori di dokumen aplikasi untuk semua foto profil.
  static const String dirName = 'profile_photos';

  /// Ekstensi gambar yang diterima (apa pun di luar ini disimpan .jpg).
  static const List<String> allowedExtensions = ['jpg', 'jpeg', 'png', 'webp'];

  /// Pilih foto dari galeri lewat pemilih sistem Android (tanpa izin
  /// baru di manifest). Null bila pengguna membatalkan. Memakai
  /// `file_picker` yang SUDAH ada di pubspec — tanpa dependensi baru.
  static Future<File?> pickFromGallery() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
    );
    final picked = res?.files.singleOrNull;
    if (picked == null) return null;
    // Android biasanya memberi path file; sebagian penyedia hanya memberi
    // bytes — tulis bytes itu ke file sementara supaya alur simpan sama.
    if (picked.path != null && picked.path!.isNotEmpty) {
      return File(picked.path!);
    }
    if (picked.bytes != null) {
      final tmp = File(p.join(
        (await getTemporaryDirectory()).path,
        'picked-${DateTime.now().millisecondsSinceEpoch}.jpg',
      ));
      await tmp.writeAsBytes(picked.bytes!);
      return tmp;
    }
    return null;
  }

  /// Simpan salinan foto ke dokumen aplikasi dan kembalikan path-nya.
  /// Foto lama pengguna itu (ekstensi apa pun) dihapus dulu supaya tidak
  /// ada dua file untuk satu pengguna.
  static Future<String> saveForUser(String userId, File source) async {
    final dir = await _dir();
    await _deleteFilesFor(userId, dir);
    final dest = File(p.join(dir.path, profilePhotoFileName(userId, extensionOf(source.path))));
    await source.copy(dest.path);
    return dest.path;
  }

  /// Hapus file foto pengguna itu (bila ada). Dipakai "Hapus Foto".
  static Future<void> deleteForUser(String userId) async {
    await _deleteFilesFor(userId, await _dir());
  }

  static Future<Directory> _dir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, dirName));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<void> _deleteFilesFor(String userId, Directory dir) async {
    if (!await dir.exists()) return;
    final prefix = _safeUserId(userId);
    await for (final e in dir.list()) {
      final name = p.basename(e.path);
      if (name == prefix || name.startsWith('$prefix.')) {
        try {
          await e.delete();
        } catch (_) {
          // File sudah hilang / terkunci — abaikan, simpan tetap jalan.
        }
      }
    }
  }
}

/// Ekstensi file dari path (huruf kecil, tanpa titik). Di luar daftar
/// yang diizinkan → 'jpg' (decoder Flutter membaca isi file, bukan
/// ekstensi, jadi PNG yang tersimpan sebagai .jpg tetap tampil).
String extensionOf(String path) {
  final ext = p.extension(path).replaceFirst('.', '').toLowerCase();
  return ProfilePhoto.allowedExtensions.contains(ext) ? ext : 'jpg';
}

/// Nama file foto untuk satu pengguna: `<userId-bersih>.<ekstensi>`.
/// userId dibersihkan ke huruf/angka/titik/dash supaya aman sebagai nama
/// file di semua perangkat ('u-siti' tetap 'u-siti').
String profilePhotoFileName(String userId, String extension) {
  final ext = ProfilePhoto.allowedExtensions.contains(extension.toLowerCase())
      ? extension.toLowerCase()
      : 'jpg';
  return '${_safeUserId(userId)}.$ext';
}

String _safeUserId(String userId) {
  final clean = userId.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');
  return clean.isEmpty ? 'user' : clean;
}

/// Path foto yang masih BISA dipakai: tidak null/kosong DAN filenya
/// masih ada di HP. Null bila tidak ada foto atau file sudah hilang —
/// pemanggil menampilkan inisial nama sebagai gantinya.
String? usablePhotoPath(String? photoPath) {
  if (photoPath == null || photoPath.trim().isEmpty) return null;
  return File(photoPath).existsSync() ? photoPath : null;
}

/// Inisial nama untuk avatar (dipakai bila tidak ada foto): 2 huruf
/// pertama dari 2 kata pertama ("Siti Masruha" → "SM"), 1 huruf bila
/// satu kata, "Y" bila nama kosong. Sama seperti logika lama layar kunci.
String initialsFor(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (parts.isEmpty) return 'Y';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts[0][0] + parts[1][0]).toUpperCase();
}
