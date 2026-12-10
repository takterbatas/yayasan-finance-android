import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

/// Lapisan sinkronisasi Supabase — PERSIAPAN v1.2.4 (offline-first).
///
/// SQLite lokal TETAP sumber kebenaran: semua pencatatan, saldo, dan laporan
/// berjalan seperti biasa tanpa Supabase. Lapisan ini HANYA menyiapkan
/// konfigurasi + pemetaan data, dan sinkronisasi NONAKTIF sampai Project URL
/// + anon key diisi (oleh user, lewat chat → disimpan di SharedPreferences).
///
/// Yang BELUM ada di versi ini (sengaja):
/// - Tidak ada pengiriman data ke jaringan (tidak ada paket http/supabase).
/// - Tidak ada pemanggilan syncNow() dari mana pun (main.dart / AppState
///   tidak diubah) — lapisan ini disiapkan, belum diaktifkan.
/// - Tidak ada RLS/kebijakan akses di file ini; itu langkah berikutnya
///   SETELAH user mengirim kredensial (lihat supabase/migration.sql).

/// Kunci penyimpanan konfigurasi di SharedPreferences.
/// TIDAK ada nilai default nyata — kosong berarti "belum dikonfigurasi".
const String kSupabaseUrlKey = 'supabase_url';
const String kSupabaseAnonKeyKey = 'supabase_anon_key';

/// Nilai yang jelas-jelas BUKAN kredensial nyata (placeholder/contoh).
/// Dipakai validasi supaya placeholder tidak lolos sebagai konfigurasi.
const List<String> _placeholderFragments = [
  'contoh',
  'example',
  'placeholder',
  'xxx',
  'your-',
  'masukkan',
  'isi_',
  '<',
  '>',
];

bool _looksLikePlaceholder(String value) {
  final lower = value.toLowerCase();
  return _placeholderFragments.any(lower.contains);
}

/// Konfigurasi Supabase (Project URL + anon key).
class SupabaseConfig {
  /// Project URL, contoh bentuk: https://abcdefghijklmnopqrst.supabase.co
  /// (BUKAN nilai nyata — hanya bentuk. Nilai nyata dikirim user lewat chat.)
  final String url;

  /// Anon key (publishable key) dari dashboard Supabase → Settings → API.
  /// BUKAN service_role key — service_role key TIDAK BOLEH masuk aplikasi.
  final String anonKey;

  const SupabaseConfig({required this.url, required this.anonKey});

  /// URL proyek yang sudah dibersihkan (tanpa spasi & tanpa garis miring
  /// akhir) — dipakai membentuk URL PostgREST.
  String get baseUrl => url.trim().replaceAll(RegExp(r'/+$'), '');

  /// Validasi URL proyek:
  /// - tidak kosong, tanpa spasi/placeholder;
  /// - harus https;
  /// - host harus berakhiran ".supabase.co" dengan sub-domain proyek yang
  ///   terisi (bukan sekadar "https://.supabase.co").
  static bool isValidUrl(String url) {
    final value = url.trim();
    if (value.isEmpty) return false;
    if (value.contains(' ') || _looksLikePlaceholder(value)) return false;
    if (!value.startsWith('https://')) return false;
    final afterScheme = value.substring('https://'.length);
    final host = afterScheme.split('/').first;
    if (!host.endsWith('.supabase.co')) return false;
    final projectRef = host.substring(0, host.length - '.supabase.co'.length);
    if (projectRef.isEmpty) return false;
    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(projectRef)) return false;
    return true;
  }

  /// Validasi anon key:
  /// - tidak kosong, tanpa spasi/placeholder;
  /// - panjang minimal 20 karakter (anon key asli berupa JWT yang panjang;
  ///   nilai pendek seperti "xxx" atau "kunci" pasti placeholder).
  static bool isValidAnonKey(String key) {
    final value = key.trim();
    if (value.isEmpty) return false;
    if (value.contains(' ') || _looksLikePlaceholder(value)) return false;
    if (value.length < 20) return false;
    return true;
  }

  /// Konfigurasi lengkap & valid (URL + key lolos validasi).
  bool get isValid => isValidUrl(url) && isValidAnonKey(anonKey);

  /// URL endpoint PostgREST untuk satu tabel, mis. untuk tabel
  /// "transactions": https://<ref>.supabase.co/rest/v1/transactions
  /// (fungsi murni — tidak menyentuh jaringan, bisa di-test).
  String restUrl(String table) => '$baseUrl/rest/v1/$table';

  /// Muat konfigurasi tersimpan. null = belum pernah diisi.
  static Future<SupabaseConfig?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final url = prefs.getString(kSupabaseUrlKey);
    final key = prefs.getString(kSupabaseAnonKeyKey);
    if (url == null || key == null) return null;
    return SupabaseConfig(url: url, anonKey: key);
  }

  /// Simpan konfigurasi. Menolak nilai yang tidak valid supaya placeholder
  /// tidak pernah tersimpan sebagai "sudah dikonfigurasi".
  static Future<void> save(SupabaseConfig config) async {
    if (!config.isValid) {
      throw StateError(
          'Konfigurasi Supabase tidak valid. URL harus https://<ref>.supabase.co dan anon key harus key asli dari dashboard Supabase.');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kSupabaseUrlKey, config.url.trim());
    await prefs.setString(kSupabaseAnonKeyKey, config.anonKey.trim());
  }

  /// Hapus konfigurasi tersimpan (kembali ke mode offline penuh).
  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(kSupabaseUrlKey);
    await prefs.remove(kSupabaseAnonKeyKey);
  }
}

/// Status hasil percobaan sinkronisasi.
enum SyncStatus {
  /// Belum ada konfigurasi valid — sinkronisasi tidak dijalankan.
  notConfigured,

  /// Sinkronisasi berhasil (dipakai implementasi mendatang).
  success,

  /// Gagal / belum bisa dijalankan (pesan ada di [SyncResult.message]).
  error,
}

/// Hasil satu percobaan sinkronisasi.
class SyncResult {
  final SyncStatus status;
  final String message;

  const SyncResult({required this.status, required this.message});

  bool get isNotConfigured => status == SyncStatus.notConfigured;
  bool get isSuccess => status == SyncStatus.success;
  bool get isError => status == SyncStatus.error;
}

/// Sinkronisasi offline-first ke Supabase (PERSIAPAN v1.2.4).
///
/// - Bila belum terkonfigurasi: [syncNow] langsung mengembalikan
///   [SyncStatus.notConfigured] TANPA menyentuh jaringan dan TANPA mengubah
///   perilaku offline apa pun.
/// - Bila sudah terkonfigurasi: pengiriman data BELUM diimplementasikan
///   (tidak ada paket http/supabase di pubspec) — [syncNow] mengembalikan
///   [SyncStatus.error] dengan penjelasan, tetap tanpa mengubah data lokal.
/// - Lapisan ini TIDAK dipanggil dari mana pun (tidak ada wiring ke
///   main.dart/AppState) sampai implementasi pengiriman selesai.
class SupabaseSync {
  /// true bila ada konfigurasi tersimpan yang valid.
  Future<bool> isConfigured() async {
    final config = await SupabaseConfig.load();
    return config != null && config.isValid;
  }

  /// Jalankan sinkronisasi sekarang.
  Future<SyncResult> syncNow() async {
    final config = await SupabaseConfig.load();
    if (config == null || !config.isValid) {
      return const SyncResult(
        status: SyncStatus.notConfigured,
        message:
            'Supabase belum dikonfigurasi. Isi Project URL + anon key dulu (Pengaturan → Supabase) — aplikasi tetap berjalan offline seperti biasa.',
      );
    }
    // Konfigurasi ada, tapi pengiriman data belum diimplementasikan pada
    // v1.2.4 (persiapan saja). Kembalikan error yang jujur — JANGAN
    // berpura-pura berhasil, dan JANGAN mengubah data lokal apa pun.
    return const SyncResult(
      status: SyncStatus.error,
      message:
          'Sinkronisasi ke Supabase belum diimplementasikan pada versi ini (persiapan v1.2.4). Data tetap tersimpan aman di perangkat (offline).',
    );
  }
}

/// Petakan satu transaksi lokal ([Tx]) ke map JSON sesuai kolom tabel
/// `transactions` di supabase/migration.sql — dipakai saat pengiriman ke
/// PostgREST nanti. Fungsi murni (tanpa jaringan, bisa di-test).
///
/// Catatan pemetaan:
/// - `date` tetap string 'yyyy-MM-dd' (kolom DATE di PostgreSQL).
/// - `is_seed` (INTEGER 0/1 di SQLite) menjadi boolean.
/// - `created_at`/`updated_at` TIDAK dikirim — database mengisinya dengan
///   DEFAULT now() saat insert.
/// - Nilai null (party, description, lampiran, reversed_by) dikirim apa
///   adanya sebagai null JSON.
Map<String, dynamic> toTransactionPayload(Tx tx) {
  return <String, dynamic>{
    'id': tx.id,
    'number': tx.number,
    'type': tx.type,
    'category': tx.category,
    'party': tx.party,
    'unit': tx.unit,
    'amount': tx.amount,
    'payment_method': tx.paymentMethod,
    'account_id': tx.accountId,
    'account_name': tx.accountName,
    'date': tx.date,
    'description': tx.description,
    'attachment_path': tx.attachmentPath,
    'attachment_name': tx.attachmentName,
    'status': tx.status,
    'created_by': tx.createdBy,
    'created_by_name': tx.createdByName,
    'is_seed': tx.isSeed == 1,
    'reversed_by': tx.reversedBy,
  };
}
