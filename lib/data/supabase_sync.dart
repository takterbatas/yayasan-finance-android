import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'database.dart';
import 'supabase_config.dart';

export 'supabase_config.dart';

/// Mesin sinkronisasi Supabase v1.2.5 (offline-first, REST langsung via
/// paket `http` — TANPA supabase_flutter).
///
/// v1.2.6 (UX): pesan error SELALU ramah (mentahan exception/URI hanya
/// masuk detail teknis); "Terakhir sinkron" hanya berubah bila BERHASIL
/// (gagal hanya mencatat "Terakhir gagal" + waktunya); tambah
/// [SupabaseSync.testConnection] (ping ringan GET master_units limit 1)
/// untuk diagnosis tanpa sinkronisasi penuh.
///
/// SQLite lokal TETAP sumber kebenaran: semua pencatatan, saldo, dan
/// laporan berjalan seperti biasa tanpa Supabase. Mesin ini hanya
/// menyalin data lokal ke Supabase (push) lalu mengambil baris yang belum
/// ada di lokal (pull), per tabel, dalam urutan tetap.
///
/// ASUMSI & BATASAN v1 (baca sebelum mengubah):
/// - Single-writer: diasumsikan hanya satu perangkat yang mengubah data
///   dalam satu waktu. Bila dua perangkat mengubah baris yang sama,
///   aturan pull di bawah menentukan pemenang — tidak ada merge per kolom.
/// - Penghapusan TIDAK tersinkron (tanpa tombstone di v1): baris yang
///   dihapus di satu perangkat tetap ada di perangkat lain / di server.
/// - Konflik pull: baris remote yang belum ada lokal selalu masuk.
///   Untuk `transactions`, remote yang `updated_at`-nya lebih baru dari
///   lokal menimpa lokal; untuk 11 tabel lain LOKAL SELALU MENANG
///   (master data & tabel turunan dianggap milik perangkat ini).
/// - Tabel `users` SENGAJA tidak disinkronkan (hash kata sandi + PIN
///   tetap lokal). Juga tidak disinkronkan: organizations,
///   organizational_units, chart_of_accounts, approvals, attachments,
///   notifications, audit_logs, change_requests.
/// - Satu kegagalan (jaringan/timeout/HTTP >= 400) pada satu tabel
///   MENGHENTIKAN seluruh sinkronisasi; pull sebuah tabel hanya diterapkan
///   setelah GET tabel itu sukses, jadi data lokal tidak berubah oleh pull
///   yang gagal.

/// Kunci penyimpanan status sinkronisasi terakhir di SharedPreferences.
const String kSyncLastAtKey = 'yafi_sync_last_at';
const String kSyncPushedKey = 'yafi_sync_pushed';
const String kSyncPulledKey = 'yafi_sync_pulled';
const String kSyncErrorKey = 'yafi_sync_error';

/// v1.2.6: kapan kegagalan terakhir terjadi + detail teknis mentahnya
/// (untuk dialog "Lihat detail teknis" — TIDAK ditampilkan sebagai teks
/// utama/SnackBar).
const String kSyncLastErrorAtKey = 'yafi_sync_last_error_at';
const String kSyncLastErrorDetailKey = 'yafi_sync_last_error_detail';

/// Batas waktu satu request HTTP.
const Duration kSyncRequestTimeout = Duration(seconds: 15);

/// Batas baris per GET pull (PostgREST).
const int kSyncPullLimit = 5000;

/// Status hasil percobaan sinkronisasi.
enum SyncStatus {
  /// Belum ada konfigurasi valid — sinkronisasi tidak dijalankan.
  notConfigured,

  /// Sinkronisasi berhasil.
  success,

  /// Gagal / belum bisa dijalankan (pesan ada di [SyncResult.message]).
  error,
}

/// Hasil satu percobaan sinkronisasi.
///
/// [message] SELALU pesan ramah untuk pengguna (tidak pernah mentahan
/// exception/URI). [technicalDetail] menyimpan mentahan teknis (kode,
/// URI, teks exception) untuk diagnostik — ditampilkan hanya lewat dialog
/// "Lihat detail teknis", bukan sebagai teks utama/SnackBar.
class SyncResult {
  final SyncStatus status;
  final String message;
  final int pushed;
  final int pulled;
  final DateTime? lastSyncAt;
  final String? technicalDetail;

  const SyncResult({
    required this.status,
    required this.message,
    this.pushed = 0,
    this.pulled = 0,
    this.lastSyncAt,
    this.technicalDetail,
  });

  bool get isNotConfigured => status == SyncStatus.notConfigured;
  bool get isSuccess => status == SyncStatus.success;
  bool get isError => status == SyncStatus.error;
}

/// Ringkasan status sinkronisasi terakhir yang tersimpan.
///
/// v1.2.6: [lastSyncAt] HANYA berubah bila sinkronisasi BERHASIL.
/// [lastErrorAt] mencatat kapan kegagalan terakhir terjadi (tanpa
/// mengubah lastSyncAt); [lastErrorDetail] menyimpan mentahan teknis
/// kegagalan terakhir untuk diagnostik.
class SyncStatusInfo {
  final DateTime? lastSyncAt;
  final int lastPushed;
  final int lastPulled;
  final String? lastError;
  final DateTime? lastErrorAt;
  final String? lastErrorDetail;

  const SyncStatusInfo({
    this.lastSyncAt,
    this.lastPushed = 0,
    this.lastPulled = 0,
    this.lastError,
    this.lastErrorAt,
    this.lastErrorDetail,
  });
}

/// true bila kegagalan ini adalah kegagalan DNS/host lookup (v1.2.6).
///
/// Tanda-tandanya: teks "Failed host lookup" / "No address associated
/// with hostname" (SocketException dari `http`, sering terbungkus
/// ClientException), atau SocketException dengan osError errorCode 7
/// (EAI_NONAME). Dipakai supaya pesan untuk DNS bisa menyarankan data
/// seluler / pengaturan DNS, bukan sekadar "periksa internet".
bool isDnsFailure(Object error) {
  final text = error.toString().toLowerCase();
  if (text.contains('failed host lookup') ||
      text.contains('no address associated with hostname')) {
    return true;
  }
  if (error is SocketException) {
    return error.osError?.errorCode == 7;
  }
  return false;
}

/// Tubuh pesan ramah (tanpa awalan tabel/aksi) untuk satu kegagalan
/// jaringan (v1.2.6). Fungsi murni — bisa di-test tanpa jaringan.
/// Pemanggil menambahkan awalan ("Gagal mengirim tabel X: ...") atau
/// memakainya langsung (tes koneksi).
String friendlySyncErrorBody(Object error) {
  if (error is TimeoutException) {
    return 'Waktu habis saat menghubungi server. Periksa koneksi internet, lalu coba lagi.';
  }
  if (isDnsFailure(error)) {
    return 'Tidak dapat menemukan server Supabase (masalah DNS). Coba pakai data seluler (matikan WiFi) atau periksa pengaturan DNS HP.';
  }
  return 'Tidak dapat terhubung ke server. Periksa koneksi internet, lalu coba lagi.';
}

/// Tubuh pesan ramah untuk jawaban HTTP >= 400 (v1.2.6). Fungsi murni.
String friendlyHttpErrorBody(int statusCode) {
  if (statusCode == 401 || statusCode == 403) {
    return 'Server menolak akses (HTTP $statusCode). Periksa pengaturan Supabase.';
  }
  if (statusCode == 404) {
    return 'Tabel tidak ditemukan di Supabase (HTTP 404). Jalankan migration.sql di SQL Editor Supabase.';
  }
  if (statusCode == 429) {
    return 'Terlalu banyak permintaan (HTTP 429). Coba lagi sebentar lagi.';
  }
  if (statusCode >= 500) {
    return 'Server Supabase sedang bermasalah (HTTP $statusCode). Coba lagi nanti.';
  }
  return 'Server menjawab HTTP $statusCode.';
}

/// Hasil tes koneksi ringan ke Supabase (v1.2.6).
class ConnectionTestResult {
  /// true bila server menjawab HTTP < 400.
  final bool success;

  /// Pesan ramah untuk pengguna.
  final String message;

  /// Detail teknis mentah (untuk diagnostik), atau null.
  final String? detail;

  const ConnectionTestResult({
    required this.success,
    required this.message,
    this.detail,
  });
}

/// Abstraksi penyimpanan lokal untuk sinkronisasi.
///
/// Dipisah dari [AppDb] supaya mesin sinkronisasi bisa di-test sebagai
/// pure Dart: sqflite TIDAK bisa dibuka di `flutter test` (lihat header
/// test/yafi_v124_data_test.dart), jadi test memakai fake implementasi
/// ini, sedangkan produksi memakai [SqliteSyncStore].
abstract class SyncLocalStore {
  /// Semua baris satu tabel (map kolom → nilai SQLite).
  Future<List<Map<String, Object?>>> readTable(String table);

  /// Satu baris berdasarkan id, atau null bila belum ada.
  Future<Map<String, Object?>?> readRow(String table, String id);

  /// Sisipkan / timpa baris-baris (upsert berdasarkan id).
  Future<void> upsertRows(String table, List<Map<String, Object?>> rows);
}

/// Implementasi produksi [SyncLocalStore] di atas [AppDb] (SQLite).
class SqliteSyncStore implements SyncLocalStore {
  final AppDb _db;

  SqliteSyncStore([AppDb? db]) : _db = db ?? AppDb.instance;

  @override
  Future<List<Map<String, Object?>>> readTable(String table) =>
      _db.dumpTable(table);

  @override
  Future<Map<String, Object?>?> readRow(String table, String id) =>
      _db.getRowById(table, id);

  @override
  Future<void> upsertRows(String table, List<Map<String, Object?>> rows) =>
      _db.upsertRows(table, rows);
}

/// Spesifikasi satu tabel yang disinkronkan: nama + kolom BOOL lokal
/// (INTEGER 0/1 di SQLite) yang harus dikonversi ke boolean JSON saat
/// push dan kembali ke 0/1 saat pull. Kolom lain dikirim apa adanya.
class _SyncTable {
  final String name;
  final Set<String> boolColumns;
  const _SyncTable(this.name, [this.boolColumns = const {}]);
}

/// Daftar tabel yang disinkronkan, DALAM URUTAN PUSH (dan pull).
/// Urutan penting: induk sebelum anak (transactions sebelum
/// journal_entries/journal_lines; receivables sebelum
/// receivable_payments; payables sebelum payable_payments).
const List<_SyncTable> _syncTables = [
  _SyncTable('master_categories', {'active'}),
  _SyncTable('master_units', {'active'}),
  _SyncTable('cash_bank_accounts', {'active'}),
  _SyncTable('transactions', {'is_seed'}),
  _SyncTable('journal_entries'),
  _SyncTable('journal_lines'),
  _SyncTable('budgets'),
  _SyncTable('receivables', {'is_seed'}),
  _SyncTable('receivable_payments'),
  _SyncTable('payables', {'is_seed'}),
  _SyncTable('payable_payments'),
  _SyncTable('reconciliations'),
];

/// Konversi satu baris lokal (SQLite) → JSON PostgREST.
/// Kolom BOOL 0/1 menjadi true/false; null tetap null; sisanya apa adanya.
/// Stempel waktu lokal berupa string ISO8601 — dikirim apa adanya;
/// Postgres TIMESTAMPTZ menerimanya.
Map<String, Object?> toRemoteRow(
    Map<String, Object?> row, Set<String> boolColumns) {
  final out = <String, Object?>{};
  for (final entry in row.entries) {
    final value = entry.value;
    if (boolColumns.contains(entry.key)) {
      out[entry.key] = switch (value) {
        null => null,
        true => true,
        false => false,
        final num n => n != 0,
        _ => value,
      };
    } else {
      out[entry.key] = value;
    }
  }
  return out;
}

/// Konversi satu baris remote (JSON PostgREST) → baris lokal (SQLite).
/// Boolean menjadi 0/1; angka 0/1 pada kolom bool dibiarkan; string
/// (termasuk TIMESTAMPTZ) diteruskan apa adanya.
Map<String, Object?> toLocalRow(
    Map<String, Object?> row, Set<String> boolColumns) {
  final out = <String, Object?>{};
  for (final entry in row.entries) {
    final value = entry.value;
    if (boolColumns.contains(entry.key) && value is bool) {
      out[entry.key] = value ? 1 : 0;
    } else {
      out[entry.key] = value;
    }
  }
  return out;
}

/// Apakah baris remote boleh menimpa baris lokal saat pull?
/// - Bila belum ada lokal: ya.
/// - Khusus `transactions`: ya bila `updated_at` remote ter-parse dan
///   lebih baru dari `updated_at` lokal. Remote `updated_at` yang tidak
///   ada (kolom belum ada di server) diperlakukan sebagai null → lokal
///   menang.
/// - Tabel lain: tidak — lokal menang (asumsi single-writer v1).
bool shouldApplyRemote({
  required String table,
  required Map<String, Object?>? local,
  required Map<String, Object?> remote,
}) {
  if (local == null) return true;
  if (table != 'transactions') return false;
  final remoteAt = _parseDateTime(remote['updated_at']);
  if (remoteAt == null) return false;
  final localAt = _parseDateTime(local['updated_at']);
  if (localAt == null) return true;
  return remoteAt.isAfter(localAt);
}

DateTime? _parseDateTime(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value);
}

/// Sinkronisasi offline-first ke Supabase.
///
/// - [syncNow] tidak pernah throw: tanpa konfigurasi valid → notConfigured
///   TANPA menyentuh jaringan; kegagalan apa pun → error dengan pesan yang
///   menyebut tabel + alasannya.
/// - [syncInBackground] tidak pernah throw; dipakai auto-sync saat
///   aplikasi dibuka (wiring oleh agen lain).
/// - Parameter `config` HANYA seam untuk test (default = konfigurasi
///   hardcode [SupabaseConfig]): test mengoper instance berisi URL/key
///   PALSU supaya tidak pernah menyentuh proyek nyata.
class SupabaseSync {
  final http.Client _client;
  final SyncLocalStore? _store;
  final SupabaseConfig _config;

  SupabaseSync({http.Client? client, SyncLocalStore? store, SupabaseConfig? config})
      : _client = client ?? http.Client(),
        _store = store,
        _config = config ?? const SupabaseConfig();

  SyncLocalStore get _localStore => _store ?? SqliteSyncStore();

  Map<String, String> get _headers => {
        'apikey': _config.endpointKey,
        'Authorization': 'Bearer ${_config.endpointKey}',
        'Content-Type': 'application/json',
      };

  /// true bila ada konfigurasi valid (URL + anon key lolos validasi).
  Future<bool> isConfigured() async => _config.isValid;

  /// Jalankan sinkronisasi sekarang (push semua tabel, lalu pull semua
  /// tabel). Tidak pernah throw.
  Future<SyncResult> syncNow() async {
    if (!_config.isValid) {
      return const SyncResult(
        status: SyncStatus.notConfigured,
        message:
            'Supabase belum dikonfigurasi. Aplikasi tetap berjalan offline seperti biasa.',
      );
    }
    var pushed = 0;
    var pulled = 0;
    try {
      final store = _localStore;
      for (final table in _syncTables) {
        pushed += await _pushTable(store, table);
      }
      for (final table in _syncTables) {
        pulled += await _pullTable(store, table);
      }
    } on _SyncFailure catch (e) {
      final result = SyncResult(
        status: SyncStatus.error,
        message: e.message,
        technicalDetail: e.detail,
        pushed: pushed,
        pulled: pulled,
      );
      await _saveStatus(result, error: e.message, detail: e.detail);
      return result;
    } catch (e) {
      // Pengaman terakhir: syncNow() tidak pernah throw apa pun.
      // Pesan tetap ramah; mentahan exception hanya masuk detail teknis.
      final message =
          'Sinkronisasi gagal: ${friendlySyncErrorBody(e)}';
      final result = SyncResult(
        status: SyncStatus.error,
        message: message,
        technicalDetail: e.toString(),
        pushed: pushed,
        pulled: pulled,
      );
      await _saveStatus(result, error: message, detail: e.toString());
      return result;
    }
    final result = SyncResult(
      status: SyncStatus.success,
      message:
          'Sinkronisasi berhasil: $pushed baris terkirim, $pulled baris baru/diperbarui dari server.',
      pushed: pushed,
      pulled: pulled,
      lastSyncAt: DateTime.now(),
    );
    await _saveStatus(result);
    return result;
  }

  /// Tes koneksi ringan ke Supabase (v1.2.6): GET satu baris
  /// master_units — untuk diagnosis tanpa menjalankan sinkronisasi penuh.
  /// Tidak pernah throw.
  Future<ConnectionTestResult> testConnection() async {
    if (!_config.isValid) {
      return const ConnectionTestResult(
        success: false,
        message: 'Supabase belum dikonfigurasi.',
      );
    }
    try {
      final response = await _client
          .get(
            Uri.parse(
                '${_config.restUrlFor('master_units')}?select=id&limit=1'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode < 400) {
        return const ConnectionTestResult(
          success: true,
          message: 'Server terjangkau.',
        );
      }
      return ConnectionTestResult(
        success: false,
        message:
            'Server tidak terjangkau — ${friendlyHttpErrorBody(response.statusCode)}',
        detail: 'HTTP ${response.statusCode}',
      );
    } on TimeoutException catch (e) {
      return ConnectionTestResult(
        success: false,
        message: 'Server tidak terjangkau — ${friendlySyncErrorBody(e)}',
        detail: e.toString(),
      );
    } catch (e) {
      return ConnectionTestResult(
        success: false,
        message: 'Server tidak terjangkau — ${friendlySyncErrorBody(e)}',
        detail: e.toString(),
      );
    }
  }

  /// Jalankan sinkronisasi di latar belakang; tidak pernah throw.
  /// Dipakai auto-sync saat aplikasi dibuka.
  Future<void> syncInBackground() async {
    try {
      await syncNow();
    } catch (_) {
      // syncNow() sendiri tidak pernah throw; pengaman ganda supaya
      // auto-sync tidak pernah menjatuhkan aplikasi.
    }
  }

  /// Status sinkronisasi terakhir yang tersimpan (null bila belum pernah
  /// ada percobaan sinkronisasi yang tercatat).
  Future<SyncStatusInfo> lastStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final atRaw = prefs.getString(kSyncLastAtKey);
    final errAtRaw = prefs.getString(kSyncLastErrorAtKey);
    return SyncStatusInfo(
      lastSyncAt: atRaw == null ? null : DateTime.tryParse(atRaw),
      lastPushed: prefs.getInt(kSyncPushedKey) ?? 0,
      lastPulled: prefs.getInt(kSyncPulledKey) ?? 0,
      lastError: prefs.getString(kSyncErrorKey),
      lastErrorAt: errAtRaw == null ? null : DateTime.tryParse(errAtRaw),
      lastErrorDetail: prefs.getString(kSyncLastErrorDetailKey),
    );
  }

  /// Simpan status terakhir (v1.2.6 — perbaikan "Terakhir sinkron"
  /// tercatat walaupun gagal):
  /// - SUKSES: perbarui lastSyncAt + terkirim/diterima, HAPUS catatan
  ///   error (pesan, waktu, detail).
  /// - GAGAL: JANGAN sentuh lastSyncAt / terkirim / diterima — tetap
  ///   menunjukkan keberhasilan terakhir; hanya catat pesan ramah,
  ///   waktu gagal, dan detail teknis.
  Future<void> _saveStatus(SyncResult result,
      {String? error, String? detail}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (result.isSuccess) {
        await prefs.setString(kSyncLastAtKey,
            (result.lastSyncAt ?? DateTime.now()).toIso8601String());
        await prefs.setInt(kSyncPushedKey, result.pushed);
        await prefs.setInt(kSyncPulledKey, result.pulled);
        await prefs.remove(kSyncErrorKey);
        await prefs.remove(kSyncLastErrorAtKey);
        await prefs.remove(kSyncLastErrorDetailKey);
      } else {
        if (error != null) {
          await prefs.setString(kSyncErrorKey, error);
          await prefs.setString(
              kSyncLastErrorAtKey, DateTime.now().toIso8601String());
        }
        if (detail != null) {
          await prefs.setString(kSyncLastErrorDetailKey, detail);
        } else {
          await prefs.remove(kSyncLastErrorDetailKey);
        }
      }
    } catch (_) {
      // Status terakhir hanya catatan — kegagalan menyimpannya tidak boleh
      // mengubah hasil sinkronisasi.
    }
  }

  /// Push satu tabel: POST .../rest/v1/<tabel>?on_conflict=id dengan
  /// Prefer resolution=merge-duplicates (upsert). Tabel kosong dilewati
  /// tanpa request. Mengembalikan jumlah baris terkirim.
  Future<int> _pushTable(SyncLocalStore store, _SyncTable table) async {
    final rows = await store.readTable(table.name);
    if (rows.isEmpty) return 0;
    final payload =
        rows.map((r) => toRemoteRow(r, table.boolColumns)).toList();
    http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(
                '${_config.restUrlFor(table.name)}?on_conflict=id'),
            headers: {
              ..._headers,
              'Prefer': 'resolution=merge-duplicates,return=minimal',
            },
            body: jsonEncode(payload),
          )
          .timeout(kSyncRequestTimeout);
    } on TimeoutException catch (e) {
      throw _SyncFailure(
        'Gagal mengirim tabel ${table.name}: ${friendlySyncErrorBody(e)}',
        e.toString(),
      );
    } catch (e) {
      throw _SyncFailure(
        'Gagal mengirim tabel ${table.name}: ${friendlySyncErrorBody(e)}',
        e.toString(),
      );
    }
    if (response.statusCode >= 400) {
      throw _SyncFailure(
        'Gagal mengirim tabel ${table.name}: ${friendlyHttpErrorBody(response.statusCode)}',
        'HTTP ${response.statusCode}: ${_truncate(response.body)}',
      );
    }
    return rows.length;
  }

  /// Pull satu tabel: GET .../rest/v1/<tabel>?select=*&limit=5000.
  /// Baris remote diterapkan hanya setelah GET sukses; aturan konflik
  /// lihat [shouldApplyRemote]. Mengembalikan jumlah baris yang
  /// diterapkan ke lokal.
  Future<int> _pullTable(SyncLocalStore store, _SyncTable table) async {
    http.Response response;
    try {
      response = await _client
          .get(
            Uri.parse(
                '${_config.restUrlFor(table.name)}?select=*&limit=$kSyncPullLimit'),
            headers: _headers,
          )
          .timeout(kSyncRequestTimeout);
    } on TimeoutException catch (e) {
      throw _SyncFailure(
        'Gagal mengambil tabel ${table.name}: ${friendlySyncErrorBody(e)}',
        e.toString(),
      );
    } catch (e) {
      throw _SyncFailure(
        'Gagal mengambil tabel ${table.name}: ${friendlySyncErrorBody(e)}',
        e.toString(),
      );
    }
    if (response.statusCode >= 400) {
      throw _SyncFailure(
        'Gagal mengambil tabel ${table.name}: ${friendlyHttpErrorBody(response.statusCode)}',
        'HTTP ${response.statusCode}: ${_truncate(response.body)}',
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw _SyncFailure(
          'Gagal mengambil tabel ${table.name}: jawaban server bukan daftar baris.');
    }
    final toApply = <Map<String, Object?>>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final remote = Map<String, Object?>.from(item);
      final id = remote['id'];
      if (id is! String || id.isEmpty) continue;
      final local = await store.readRow(table.name, id);
      if (shouldApplyRemote(table: table.name, local: local, remote: remote)) {
        toApply.add(toLocalRow(remote, table.boolColumns));
      }
    }
    if (toApply.isNotEmpty) {
      await store.upsertRows(table.name, toApply);
    }
    return toApply.length;
  }
}

/// Kegagalan sinkronisasi pada satu tabel (internal — diterjemahkan
/// menjadi [SyncResult] error oleh [SupabaseSync.syncNow]).
/// [message] = pesan ramah untuk pengguna; [detail] = mentahan teknis
/// (exception/HTTP body, dipotong) untuk dialog diagnostik.
class _SyncFailure implements Exception {
  final String message;
  final String? detail;
  _SyncFailure(this.message, [this.detail]);
  @override
  String toString() => message;
}

/// Potong teks teknis untuk disimpan sebagai detail diagnostik.
String _truncate(String text, [int max = 300]) =>
    text.length <= max ? text : '${text.substring(0, max)}…';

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
///
/// Dipertahankan dari stub v1.2.4 untuk kompatibilitas; mesin v1.2.5
/// memakai pemetaan generik [toRemoteRow] (yang JUGA mengirim
/// created_at/updated_at lokal apa adanya).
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
