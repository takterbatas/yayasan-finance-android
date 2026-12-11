import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/supabase_sync.dart';

import 'test_auth_helper.dart';

/// Test v1.2.6 — UX sinkronisasi Supabase.
///
/// Yang diuji:
/// - Pesan error RAMAH: DNS/timeout/HTTP tidak pernah menampilkan mentahan
///   exception/URI sebagai teks utama; detail teknis hanya tersimpan di
///   [SyncResult.technicalDetail] / [SyncStatusInfo.lastErrorDetail].
/// - "Terakhir sinkron" HANYA berubah bila BERHASIL; gagal hanya mencatat
///   "Terakhir gagal" + waktunya (lastErrorAt), tanpa mengubah lastSyncAt
///   dan terkirim/diterima dari keberhasilan terakhir.
/// - [SupabaseSync.testConnection]: ping ringan GET master_units limit 1.

/// URL + anon key PALSU untuk test (bukan dari proyek Supabase mana pun).
const String _fakeAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.fake-payload-untuk-test-saja-bukan-key-nyata';
const _fakeConfig = SupabaseConfig(
  url: 'https://abcdefghijklmnopqrst.supabase.co',
  anonKey: _fakeAnonKey,
);

/// Mentahan exception PERSIS seperti yang dilihat user di HP
/// (2026-12-10): ClientException membungkus SocketException DNS.
const String _realDnsErrorText =
    "ClientException with SocketException: Failed host lookup: "
    "'sqdrswfteyxdzawylpxm.supabase.co' (OS Error: No address associated "
    "with hostname, errno = 7), "
    "uri=https://sqdrswfteyxdzawylpxm.supabase.co/rest/v1/master_categories?on_conflict=id";

class _FakeStore implements SyncLocalStore {
  final Map<String, Map<String, Map<String, Object?>>> _tables = {};

  void seed(String table, List<Map<String, Object?>> rows) {
    final t = _tables.putIfAbsent(table, () => {});
    for (final r in rows) {
      t[r['id'] as String] = Map<String, Object?>.from(r);
    }
  }

  @override
  Future<List<Map<String, Object?>>> readTable(String table) async =>
      _tables[table]?.values.map(Map<String, Object?>.from).toList() ?? [];

  @override
  Future<Map<String, Object?>?> readRow(String table, String id) async {
    final row = _tables[table]?[id];
    return row == null ? null : Map<String, Object?>.from(row);
  }

  @override
  Future<void> upsertRows(String table, List<Map<String, Object?>> rows) async {
    final t = _tables.putIfAbsent(table, () => {});
    for (final r in rows) {
      final id = r['id'] as String;
      t[id] = {...?t[id], ...r};
    }
  }
}

MockClient _mockClient({
  int getStatus = 200,
  bool throwDns = false,
  bool throwOnRequest = false,
}) {
  return MockClient((request) async {
    if (throwDns) throw http.ClientException(_realDnsErrorText);
    if (throwOnRequest) throw http.ClientException('jaringan putus');
    if (request.method == 'POST') return http.Response('', 201);
    if (request.method == 'GET') {
      return http.Response('[]', getStatus,
          headers: {'content-type': 'application/json'});
    }
    return http.Response('method tidak didukung', 405);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('pesan ramah (fungsi murni)', () {
    test('DNS persis seperti di HP user → saran data seluler, tanpa host/URI', () {
      expect(isDnsFailure(http.ClientException(_realDnsErrorText)), isTrue);
      final body = friendlySyncErrorBody(http.ClientException(_realDnsErrorText));
      expect(body, contains('DNS'));
      expect(body, contains('data seluler'));
      expect(body, contains('pengaturan DNS'));
      expect(body, isNot(contains('sqdrswfteyxdzawylpxm')));
      expect(body, isNot(contains('uri=')));
      expect(body, isNot(contains('Failed host lookup')));
    });

    test('SocketException errno 7 → DNS', () {
      final e = SocketException('gagal',
          osError: OSError('No address associated with hostname', 7));
      expect(isDnsFailure(e), isTrue);
      expect(friendlySyncErrorBody(e), contains('DNS'));
    });

    test('SocketException biasa (bukan DNS) → pesan koneksi umum', () {
      final e = SocketException('Connection refused',
          osError: OSError('Connection refused', 111));
      expect(isDnsFailure(e), isFalse);
      final body = friendlySyncErrorBody(e);
      expect(body, contains('Tidak dapat terhubung'));
      expect(body, isNot(contains('DNS')));
    });

    test('TimeoutException → pesan waktu habis', () {
      final body = friendlySyncErrorBody(
          TimeoutException('Future not completed', const Duration(seconds: 15)));
      expect(body, contains('Waktu habis'));
    });

    test('ClientException umum → pesan koneksi umum, bukan DNS', () {
      final body = friendlySyncErrorBody(http.ClientException('jaringan putus'));
      expect(isDnsFailure(http.ClientException('jaringan putus')), isFalse);
      expect(body, contains('Tidak dapat terhubung'));
      expect(body, isNot(contains('DNS')));
    });

    test('HTTP: 401/404/429/500/lain → kode disebut, saran sesuai', () {
      expect(friendlyHttpErrorBody(401), contains('401'));
      expect(friendlyHttpErrorBody(403), contains('403'));
      expect(friendlyHttpErrorBody(404), contains('404'));
      expect(friendlyHttpErrorBody(404), contains('migration.sql'));
      expect(friendlyHttpErrorBody(429), contains('429'));
      expect(friendlyHttpErrorBody(500), contains('500'));
      expect(friendlyHttpErrorBody(418), contains('418'));
    });
  });

  group('terakhir sinkron hanya berubah bila berhasil', () {
    test('gagal setelah sukses → lastSyncAt tetap, lastErrorAt terisi', () async {
      final store = _FakeStore();
      final syncOk = syncWithFakeSession(
          client: _mockClient(), store: store, config: _fakeConfig);
      final ok = await syncOk.syncNow();
      expect(ok.isSuccess, isTrue);
      final firstAt = (await syncOk.lastStatus()).lastSyncAt;
      expect(firstAt, isNotNull);

      // Gagal DNS pada percobaan berikut.
      store.seed('master_categories', [
        {'id': 'cat-1', 'type': 'pemasukan', 'name': 'Donasi', 'active': 1, 'sort_order': 1, 'created_at': '2026-12-10T08:00:00.000'},
      ]);
      final syncFail = syncWithFakeSession(
          client: _mockClient(throwDns: true), store: store, config: _fakeConfig);
      final fail = await syncFail.syncNow();
      expect(fail.isError, isTrue);
      // Pesan utama ramah (DNS), mentahan hanya di detail teknis.
      expect(fail.message, contains('DNS'));
      expect(fail.message, isNot(contains('sqdrswfteyxdzawylpxm')));
      expect(fail.technicalDetail, contains('Failed host lookup'));

      final status = await syncFail.lastStatus();
      expect(status.lastSyncAt, firstAt,
          reason: 'Terakhir sinkron tidak boleh berubah saat gagal');
      expect(status.lastError, contains('DNS'));
      expect(status.lastErrorAt, isNotNull);
      expect(status.lastErrorDetail, contains('Failed host lookup'));
      expect(status.lastPushed, 0);
      expect(status.lastPulled, 0);
    });

    test('gagal sebelum pernah sukses → lastSyncAt null (Belum pernah)', () async {
      final store = _FakeStore();
      store.seed('master_categories', [
        {'id': 'cat-1', 'type': 'pemasukan', 'name': 'Donasi', 'active': 1, 'sort_order': 1, 'created_at': '2026-12-10T08:00:00.000'},
      ]);
      final sync = syncWithFakeSession(
          client: _mockClient(throwDns: true), store: store, config: _fakeConfig);
      final result = await sync.syncNow();
      expect(result.isError, isTrue);
      final status = await sync.lastStatus();
      expect(status.lastSyncAt, isNull);
      expect(status.lastError, isNotNull);
      expect(status.lastErrorAt, isNotNull);
    });

    test('sukses kedua menghapus catatan gagal sebelumnya', () async {
      final store = _FakeStore();
      store.seed('master_categories', [
        {'id': 'cat-1', 'type': 'pemasukan', 'name': 'Donasi', 'active': 1, 'sort_order': 1, 'created_at': '2026-12-10T08:00:00.000'},
      ]);
      final fail = syncWithFakeSession(
          client: _mockClient(throwOnRequest: true),
          store: store,
          config: _fakeConfig);
      expect((await fail.syncNow()).isError, isTrue);
      expect((await fail.lastStatus()).lastError, isNotNull);

      final ok = syncWithFakeSession(
          client: _mockClient(), store: store, config: _fakeConfig);
      expect((await ok.syncNow()).isSuccess, isTrue);
      final status = await ok.lastStatus();
      expect(status.lastSyncAt, isNotNull);
      expect(status.lastError, isNull);
      expect(status.lastErrorAt, isNull);
      expect(status.lastErrorDetail, isNull);
    });
  });

  group('testConnection', () {
    test('server menjawab 200 → Server terjangkau', () async {
      final sync = syncWithFakeSession(
          client: _mockClient(), store: _FakeStore(), config: _fakeConfig);
      final result = await sync.testConnection();
      expect(result.success, isTrue);
      expect(result.message, 'Server terjangkau.');
    });

    test('DNS gagal → tidak terjangkau + saran data seluler', () async {
      final sync = syncWithFakeSession(
          client: _mockClient(throwDns: true),
          store: _FakeStore(),
          config: _fakeConfig);
      final result = await sync.testConnection();
      expect(result.success, isFalse);
      expect(result.message, contains('Server tidak terjangkau'));
      expect(result.message, contains('DNS'));
      expect(result.message, contains('data seluler'));
      expect(result.detail, contains('Failed host lookup'));
    });

    test('HTTP 500 → tidak terjangkau + kode disebut', () async {
      final sync = syncWithFakeSession(
          client: _mockClient(getStatus: 500),
          store: _FakeStore(),
          config: _fakeConfig);
      final result = await sync.testConnection();
      expect(result.success, isFalse);
      expect(result.message, contains('500'));
    });

    test('tanpa konfigurasi → tidak terjangkau tanpa jaringan', () async {
      // PENTING: const SupabaseConfig() TANPA argumen justru berisi
      // konfigurasi produksi (default = nilai statis) — jadi untuk
      // menguji jalur notConfigured harus dioper URL/key kosong.
      final sync = syncWithFakeSession(
          client: _mockClient(),
          store: _FakeStore(),
          config: const SupabaseConfig(url: '', anonKey: ''));
      final result = await sync.testConnection();
      expect(result.success, isFalse);
      expect(result.message, contains('belum dikonfigurasi'));
    });
  });
}
