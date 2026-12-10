import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/supabase_sync.dart';
import 'package:yayasan_finance/models/models.dart';

/// Test v1.2.4 — PERSIAPAN Supabase (offline-first, sinkronisasi belum aktif):
/// - SQLite tetap sumber kebenaran; lapisan sync nonaktif sampai URL + key
///   diisi (tidak ada kredensial nyata di file mana pun — hanya placeholder).
/// - SupabaseConfig menolak kosong/placeholder/URL salah; menerima URL
///   https://<ref>.supabase.co yang valid.
/// - restUrl() membentuk URL PostgREST; toTransactionPayload() memetakan
///   satu Tx ke map JSON sesuai kolom tabel transactions di migration.sql.
/// - syncNow() tanpa konfigurasi → notConfigured TANPA menyentuh jaringan
///   dan TANPA mengubah perilaku offline apa pun.
/// - Tidak ada dependensi baru (hanya dart + shared_preferences yang sudah
///   ada) dan tidak ada wiring ke main.dart/AppState.

/// Anon key PALSU untuk test — panjang seperti JWT asli, tapi bukan key
/// nyata (bukan dari proyek Supabase mana pun).
const String _fakeAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.fake-payload-untuk-test-saja-bukan-key-nyata';

Tx _sampleTx({int isSeed = 0}) => Tx(
      id: 'seed-tx-1',
      number: 'TRX-2026-0001',
      type: 'pemasukan',
      category: 'Donasi',
      party: 'Hamba Allah',
      unit: 'Lazisda',
      amount: 5000000,
      paymentMethod: 'Transfer Bank',
      accountId: 'acc-bri',
      accountName: 'BRI',
      date: '2026-12-10',
      description: 'Donasi pembangunan',
      status: 'tercatat',
      createdBy: 'u-bendahara',
      createdByName: 'Ahmad Fauzi',
      isSeed: isSeed,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SupabaseConfig — validasi URL', () {
    test('URL kosong ditolak', () {
      expect(SupabaseConfig.isValidUrl(''), isFalse);
      expect(SupabaseConfig.isValidUrl('   '), isFalse);
    });

    test('URL placeholder ditolak', () {
      expect(SupabaseConfig.isValidUrl('https://contoh.supabase.co'), isFalse);
      expect(SupabaseConfig.isValidUrl('https://xxx.supabase.co'), isFalse);
      expect(
          SupabaseConfig.isValidUrl('https://<ref>.supabase.co'), isFalse);
    });

    test('URL http (bukan https) ditolak', () {
      expect(SupabaseConfig.isValidUrl('http://abc123.supabase.co'), isFalse);
    });

    test('URL bukan *.supabase.co ditolak', () {
      expect(SupabaseConfig.isValidUrl('https://example.com'), isFalse);
      expect(
          SupabaseConfig.isValidUrl('https://supabase.co.evil.com'), isFalse);
    });

    test('URL tanpa ref proyek ditolak', () {
      expect(SupabaseConfig.isValidUrl('https://.supabase.co'), isFalse);
    });

    test('URL https *.supabase.co yang valid diterima', () {
      expect(SupabaseConfig.isValidUrl('https://mjgwmoapdancbtmmzkdb.supabase.co'),
          isTrue);
      expect(
          SupabaseConfig.isValidUrl('https://abcdefghijklmnopqrst.supabase.co'),
          isTrue);
    });
  });

  group('SupabaseConfig — validasi anon key', () {
    test('key kosong/pendek ditolak', () {
      expect(SupabaseConfig.isValidAnonKey(''), isFalse);
      expect(SupabaseConfig.isValidAnonKey('xxx'), isFalse);
      expect(SupabaseConfig.isValidAnonKey('kunci-rahasia'), isFalse);
    });

    test('key placeholder ditolak', () {
      expect(SupabaseConfig.isValidAnonKey('ISI_ANON_KEY_DISINI_xxxx'), isFalse);
      expect(
          SupabaseConfig.isValidAnonKey('contoh-anon-key-yang-panjang'), isFalse);
    });

    test('key panjang non-placeholder diterima', () {
      expect(SupabaseConfig.isValidAnonKey(_fakeAnonKey), isTrue);
    });
  });

  group('SupabaseConfig — simpan/muat (SharedPreferences)', () {
    test('load() null bila belum pernah diisi', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await SupabaseConfig.load(), isNull);
    });

    test('save() menolak konfigurasi tidak valid', () async {
      SharedPreferences.setMockInitialValues({});
      expect(
        () => SupabaseConfig.save(const SupabaseConfig(
            url: 'https://contoh.supabase.co', anonKey: _fakeAnonKey)),
        throwsStateError,
      );
      expect(await SupabaseConfig.load(), isNull);
    });

    test('save() + load() menyimpan konfigurasi valid', () async {
      SharedPreferences.setMockInitialValues({});
      const config = SupabaseConfig(
        url: 'https://abcdefghijklmnopqrst.supabase.co',
        anonKey: _fakeAnonKey,
      );
      await SupabaseConfig.save(config);
      final loaded = await SupabaseConfig.load();
      expect(loaded, isNotNull);
      expect(loaded!.url, config.url);
      expect(loaded.isValid, isTrue);
    });

    test('clear() menghapus konfigurasi', () async {
      SharedPreferences.setMockInitialValues({
        'supabase_url': 'https://abcdefghijklmnopqrst.supabase.co',
        'supabase_anon_key': _fakeAnonKey,
      });
      await SupabaseConfig.clear();
      expect(await SupabaseConfig.load(), isNull);
    });
  });

  group('restUrl — pembentuk URL PostgREST (murni, tanpa jaringan)', () {
    test('membentuk URL tabel yang benar', () {
      const config = SupabaseConfig(
        url: 'https://abcdefghijklmnopqrst.supabase.co',
        anonKey: _fakeAnonKey,
      );
      expect(config.restUrl('transactions'),
          'https://abcdefghijklmnopqrst.supabase.co/rest/v1/transactions');
      expect(config.restUrl('journal_entries'),
          'https://abcdefghijklmnopqrst.supabase.co/rest/v1/journal_entries');
    });

    test('garis miring akhir pada URL dibersihkan', () {
      const config = SupabaseConfig(
        url: 'https://abcdefghijklmnopqrst.supabase.co///',
        anonKey: _fakeAnonKey,
      );
      expect(config.restUrl('transactions'),
          'https://abcdefghijklmnopqrst.supabase.co/rest/v1/transactions');
    });
  });

  group('toTransactionPayload — pemetaan Tx ke JSON (murni)', () {
    test('memetakan semua field transaksi dengan benar', () {
      final payload = toTransactionPayload(_sampleTx());
      expect(payload['id'], 'seed-tx-1');
      expect(payload['number'], 'TRX-2026-0001');
      expect(payload['type'], 'pemasukan');
      expect(payload['category'], 'Donasi');
      expect(payload['party'], 'Hamba Allah');
      expect(payload['unit'], 'Lazisda');
      expect(payload['amount'], 5000000);
      expect(payload['payment_method'], 'Transfer Bank');
      expect(payload['account_id'], 'acc-bri');
      expect(payload['account_name'], 'BRI');
      expect(payload['date'], '2026-12-10');
      expect(payload['description'], 'Donasi pembangunan');
      expect(payload['status'], 'tercatat');
      expect(payload['created_by'], 'u-bendahara');
      expect(payload['created_by_name'], 'Ahmad Fauzi');
      expect(payload['reversed_by'], isNull);
      // is_seed INTEGER 0/1 di SQLite → boolean di PostgreSQL.
      expect(payload['is_seed'], isFalse);
      // created_at/updated_at diisi database (DEFAULT now()), bukan payload.
      expect(payload.containsKey('created_at'), isFalse);
      expect(payload.containsKey('updated_at'), isFalse);
    });

    test('is_seed = 1 menjadi true; nilai null dipertahankan', () {
      final payload = toTransactionPayload(_sampleTx(isSeed: 1));
      expect(payload['is_seed'], isTrue);
      expect(payload['party'], isNotNull);
      final txTanpaPihak = Tx(
        id: 'tx-2',
        number: 'TRX-2026-0002',
        type: 'pengeluaran',
        category: 'Operasional',
        unit: 'Kesslog',
        amount: 100000,
        paymentMethod: 'Tunai',
        accountId: 'acc-kas',
        accountName: 'Kas Tunai',
        date: '2026-12-10',
        status: 'tercatat',
        createdBy: 'u-bendahara',
        createdByName: 'Ahmad Fauzi',
      );
      final payload2 = toTransactionPayload(txTanpaPihak);
      expect(payload2['party'], isNull);
      expect(payload2['description'], isNull);
      expect(payload2['attachment_path'], isNull);
      expect(payload2['is_seed'], isFalse);
    });
  });

  group('SupabaseSync — syncNow tanpa konfigurasi', () {
    test('tanpa config tersimpan → notConfigured', () async {
      SharedPreferences.setMockInitialValues({});
      final sync = SupabaseSync();
      expect(await sync.isConfigured(), isFalse);
      final result = await sync.syncNow();
      expect(result.status, SyncStatus.notConfigured);
      expect(result.isNotConfigured, isTrue);
      expect(result.message, contains('belum dikonfigurasi'));
    });

    test('config placeholder tersimpan → tetap notConfigured', () async {
      // Simulasi .env placeholder yang sempat tersimpan: validasi menolaknya
      // sehingga sinkronisasi tetap tidak berjalan.
      SharedPreferences.setMockInitialValues({
        'supabase_url': 'https://contoh.supabase.co',
        'supabase_anon_key': 'ISI_ANON_KEY',
      });
      final sync = SupabaseSync();
      expect(await sync.isConfigured(), isFalse);
      final result = await sync.syncNow();
      expect(result.status, SyncStatus.notConfigured);
    });

    test('config valid tersimpan → isConfigured true, tapi sync belum diimplementasikan', () async {
      SharedPreferences.setMockInitialValues({
        'supabase_url': 'https://abcdefghijklmnopqrst.supabase.co',
        'supabase_anon_key': _fakeAnonKey,
      });
      final sync = SupabaseSync();
      expect(await sync.isConfigured(), isTrue);
      // Pengiriman belum diimplementasikan di v1.2.4: hasilnya error yang
      // jujur — bukan klaim berhasil, dan data lokal tidak disentuh.
      final result = await sync.syncNow();
      expect(result.status, SyncStatus.error);
      expect(result.isError, isTrue);
      expect(result.message, contains('belum diimplementasikan'));
    });
  });
}
