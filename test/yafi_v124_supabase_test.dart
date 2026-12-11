import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/supabase_sync.dart';
import 'package:yayasan_finance/models/models.dart';

import 'test_auth_helper.dart';

/// Test v1.2.4 — PERSIAPAN Supabase (offline-first), diperbarui ke
/// kontrak v1.2.5:
/// - Validasi URL/anon key + restUrl() + toTransactionPayload() dipertahankan.
/// - Konfigurasi TIDAK LAGI di SharedPreferences (load/save/clear v1.2.4
///   dihapus): sejak v1.2.5 URL + anon key hardcode di
///   lib/data/supabase_config.dart (semua instalasi memakai database yang
///   sama). Test di sini TIDAK menulis nilai key nyata — hanya memeriksa
///   bentuk/validitasnya.
/// - syncNow() v1.2.4 ("belum diimplementasikan") diganti mesin v1.2.5;
///   pengujian mesin selengkapnya ada di test/yafi_v125_test.dart.
///   Di sini hanya dua smoke test: notConfigured (config kosong) dan
///   success melawan server kosong (MockClient).

/// Anon key PALSU untuk test — panjang seperti JWT asli, tapi bukan key
/// nyata (bukan dari proyek Supabase mana pun).
const String _fakeAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.fake-payload-untuk-test-saja-bukan-key-nyata';

/// Fake penyimpanan lokal minimal untuk smoke test sync di file ini.
class _FakeStore implements SyncLocalStore {
  @override
  Future<List<Map<String, Object?>>> readTable(String table) async => [];
  @override
  Future<Map<String, Object?>?> readRow(String table, String id) async => null;
  @override
  Future<void> upsertRows(String table, List<Map<String, Object?>> rows) async {}
}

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

  group('SupabaseConfig — konfigurasi statis v1.2.5', () {
    test('konfigurasi hardcode valid (URL *.supabase.co + anon key panjang)', () {
      expect(SupabaseConfig.isValidUrl(SupabaseConfig.url), isTrue);
      expect(SupabaseConfig.isValidAnonKey(SupabaseConfig.anonKey), isTrue);
      expect(SupabaseConfig.isConfigured, isTrue);
    });

    test('instance default sama dengan nilai statis; override kosong tidak valid', () {
      const def = SupabaseConfig();
      expect(def.endpointUrl, SupabaseConfig.url);
      expect(def.endpointKey, SupabaseConfig.anonKey);
      expect(def.isValid, isTrue);
      const empty = SupabaseConfig(url: '', anonKey: '');
      expect(empty.isValid, isFalse);
    });
  });

  group('restUrl — pembentuk URL PostgREST (murni, tanpa jaringan)', () {
    test('membentuk URL tabel yang benar', () {
      expect(SupabaseConfig.restUrl('transactions'),
          '${SupabaseConfig.url}/rest/v1/transactions');
      expect(SupabaseConfig.restUrl('journal_entries'),
          '${SupabaseConfig.url}/rest/v1/journal_entries');
    });

    test('garis miring akhir pada URL dibersihkan', () {
      const config = SupabaseConfig(
        url: 'https://abcdefghijklmnopqrst.supabase.co///',
      );
      expect(config.baseUrl, 'https://abcdefghijklmnopqrst.supabase.co');
      expect(config.restUrlFor('transactions'),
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

  group('SupabaseSync — syncNow (mesin v1.2.5, smoke test)', () {
    test('config kosong → notConfigured, NOL request HTTP', () async {
      SharedPreferences.setMockInitialValues({});
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        return http.Response('[]', 200);
      });
      final sync = syncWithFakeSession(
        client: client,
        store: _FakeStore(),
        config: const SupabaseConfig(url: '', anonKey: ''),
      );
      expect(await sync.isConfigured(), isFalse);
      final result = await sync.syncNow();
      expect(result.status, SyncStatus.notConfigured);
      expect(result.isNotConfigured, isTrue);
      expect(calls, 0);
    });

    test('config valid + server kosong → success, pushed/pulled 0', () async {
      SharedPreferences.setMockInitialValues({});
      final client = MockClient((request) async {
        if (request.method == 'POST') return http.Response('', 201);
        return http.Response(jsonEncode([]), 200,
            headers: {'content-type': 'application/json'});
      });
      final sync = syncWithFakeSession(
        client: client,
        store: _FakeStore(),
        config: const SupabaseConfig(
          url: 'https://abcdefghijklmnopqrst.supabase.co',
          anonKey: _fakeAnonKey,
        ),
      );
      expect(await sync.isConfigured(), isTrue);
      final result = await sync.syncNow();
      expect(result.status, SyncStatus.success);
      expect(result.isSuccess, isTrue);
      expect((result.pushed, result.pulled), (0, 0));
    });
  });
}
