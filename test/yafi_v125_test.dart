import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/supabase_sync.dart';

import 'test_auth_helper.dart';

/// Test v1.2.5 — Mesin sinkronisasi Supabase (REST via paket http).
///
/// Pure Dart: sqflite TIDAK bisa dibuka di `flutter test` (lihat header
/// test/yafi_v124_data_test.dart), jadi penyimpanan lokal diganti fake
/// [SyncLocalStore] dan jaringan diganti [MockClient]. TIDAK ADA
/// kredensial nyata di file ini — konfigurasi test memakai URL + key
/// PALSU; konfigurasi produksi (hardcode) TIDAK PERNAH dipakai di test.
///
/// Yang diuji:
/// - tanpa konfigurasi valid → notConfigured, NOL request HTTP.
/// - push: POST + on_conflict=id + header Prefer/apikey + bool 0/1 → true/false.
/// - pull: baris remote baru masuk; transaksi lokal yang lebih baru TIDAK
///   ditimpa remote yang lebih lama; master data lokal TIDAK ditimpa remote.
/// - gagal jaringan / HTTP >= 400 → error menyebut tabel, store utuh.
/// - konversi bool 0/1 ↔ true/false dan passthrough tanggal/ISO.

/// URL + anon key PALSU untuk test — panjang seperti aslinya, tapi bukan
/// key nyata (bukan dari proyek Supabase mana pun).
const String _fakeAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.fake-payload-untuk-test-saja-bukan-key-nyata';
const _fakeConfig = SupabaseConfig(
  url: 'https://abcdefghijklmnopqrst.supabase.co',
  anonKey: _fakeAnonKey,
);

/// Fake penyimpanan lokal: map tabel → map id → baris. Upsert menggabung
/// kolom (seperti ON CONFLICT ... DO UPDATE SET col=excluded.col).
class _FakeStore implements SyncLocalStore {
  final Map<String, Map<String, Map<String, Object?>>> _tables = {};

  void seed(String table, List<Map<String, Object?>> rows) {
    final t = _tables.putIfAbsent(table, () => {});
    for (final r in rows) {
      t[r['id'] as String] = Map<String, Object?>.from(r);
    }
  }

  Map<String, Map<String, Map<String, Object?>>> snapshot() => {
        for (final e in _tables.entries)
          e.key: {
            for (final r in e.value.entries) r.key: Map.of(r.value),
          },
      };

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

/// MockClient yang menjawab GET dari [remote] (per tabel) dan mencatat
/// semua request ke [requests]. POST dijawab [postStatus].
MockClient _mockClient(
  List<http.Request> requests, {
  Map<String, List<Map<String, Object?>>> remote = const {},
  int postStatus = 201,
  bool throwOnRequest = false,
  bool throwOnGet = false,
}) {
  return MockClient((request) async {
    requests.add(request);
    if (throwOnRequest) throw http.ClientException('jaringan putus');
    if (request.method == 'GET' && throwOnGet) {
      throw http.ClientException('jaringan putus');
    }
    if (request.method == 'POST') {
      return http.Response('', postStatus);
    }
    if (request.method == 'GET') {
      final table = request.url.pathSegments.last;
      final rows = remote[table] ?? const <Map<String, Object?>>[];
      return http.Response(jsonEncode(rows), 200,
          headers: {'content-type': 'application/json'});
    }
    return http.Response('method tidak didukung', 405);
  });
}

Map<String, Object?> _txRow({
  required String id,
  required int amount,
  required String updatedAt,
  String date = '2026-12-10',
}) =>
    {
      'id': id,
      'number': 'TRX-2026-$id',
      'type': 'pemasukan',
      'category': 'Donasi',
      'party': 'Hamba Allah',
      'unit': 'Lazisda',
      'amount': amount,
      'payment_method': 'Transfer Bank',
      'account_id': 'acc-bri',
      'account_name': 'BRI',
      'date': date,
      'description': 'Donasi',
      'attachment_path': null,
      'attachment_name': null,
      'status': 'tercatat',
      'created_by': 'u-bendahara',
      'created_by_name': 'Ahmad Fauzi',
      'is_seed': 0,
      'reversed_by': null,
      'created_at': '2026-12-10T08:00:00.000',
      'updated_at': updatedAt,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('sync tanpa konfigurasi', () {
    test('notConfigured, NOL request HTTP, store tidak disentuh', () async {
      final store = _FakeStore();
      store.seed('master_categories', [
        {'id': 'cat-1', 'type': 'pemasukan', 'name': 'Donasi', 'active': 1, 'sort_order': 1, 'created_at': '2026-12-10T08:00:00.000'},
      ]);
      final before = store.snapshot();
      final requests = <http.Request>[];
      final sync = syncWithFakeSession(
        client: _mockClient(requests),
        store: store,
        // Konfigurasi kosong/invalid (seam test) — produksi memakai
        // konfigurasi hardcode yang valid, jadi jalur ini hanya terjadi
        // bila konfigurasi rusak.
        config: const SupabaseConfig(url: '', anonKey: ''),
      );
      expect(await sync.isConfigured(), isFalse);
      final result = await sync.syncNow();
      expect(result.status, SyncStatus.notConfigured);
      expect(result.isNotConfigured, isTrue);
      expect(requests, isEmpty);
      expect(store.snapshot(), before);
    });
  });

  group('push', () {
    test('POST on_conflict=id + header Prefer/apikey + bool 0/1 → true/false', () async {
      final store = _FakeStore();
      store.seed('master_categories', [
        {'id': 'cat-1', 'type': 'pemasukan', 'name': 'Donasi', 'active': 0, 'sort_order': 1, 'created_at': '2026-12-10T08:00:00.000'},
      ]);
      store.seed('master_units', [
        {'id': 'mu-1', 'name': 'Lazisda', 'active': 1, 'sort_order': 1, 'opening_balance': 1000000, 'created_at': '2026-12-10T08:00:00.000'},
      ]);
      store.seed('transactions', [_txRow(id: 'tx-1', amount: 5000000, updatedAt: '2026-12-10T08:00:00.000')..['is_seed'] = 1]);
      final requests = <http.Request>[];
      final sync = syncWithFakeSession(
          client: _mockClient(requests), store: store, config: _fakeConfig);
      final result = await sync.syncNow();

      expect(result.status, SyncStatus.success);
      expect(result.isSuccess, isTrue);
      expect(result.pushed, 3);
      expect(result.pulled, 0);

      final posts = requests.where((r) => r.method == 'POST').toList();
      // Hanya 3 tabel berisi yang di-POST; tabel kosong dilewati.
      expect(posts.length, 3);
      for (final post in posts) {
        expect(post.url.queryParameters['on_conflict'], 'id');
        expect(post.headers['apikey'], _fakeAnonKey);
        // v1.3.0: Authorization memakai JWT SESI AUTH pengguna, BUKAN
        // anon key (anon key hanya tersisa sebagai header apikey).
        expect(post.headers['Authorization'], 'Bearer $kFakeJwt');
        expect(post.headers['Authorization'],
            isNot('Bearer $_fakeAnonKey'));
        expect(post.headers['Content-Type'], contains('application/json'));
        expect(post.headers['Prefer'], contains('resolution=merge-duplicates'));
        expect(post.headers['Prefer'], contains('return=minimal'));
      }
      // Tabel kosong tetap di-GET (pull) — 12 tabel.
      expect(requests.where((r) => r.method == 'GET').length, 12);
      for (final req in requests) {
        expect(req.headers['apikey'], _fakeAnonKey);
      }

      final catBody = jsonDecode(
          posts.firstWhere((r) => r.url.path.contains('master_categories')).body) as List;
      expect(catBody.single['active'], isFalse); // 0 → false
      final unitBody = jsonDecode(
          posts.firstWhere((r) => r.url.path.contains('master_units')).body) as List;
      expect(unitBody.single['active'], isTrue); // 1 → true
      expect(unitBody.single['opening_balance'], 1000000);
      final txBody = jsonDecode(
          posts.firstWhere((r) => r.url.path.contains('transactions')).body) as List;
      expect(txBody.single['is_seed'], isTrue); // 1 → true
      expect(txBody.single['date'], '2026-12-10'); // tanggal apa adanya
      expect(txBody.single['created_at'], '2026-12-10T08:00:00.000');
    });

    test('HTTP 500 saat push → error menyebut tabel', () async {
      final store = _FakeStore();
      store.seed('master_categories', [
        {'id': 'cat-1', 'type': 'pemasukan', 'name': 'Donasi', 'active': 1, 'sort_order': 1, 'created_at': '2026-12-10T08:00:00.000'},
      ]);
      final requests = <http.Request>[];
      final sync = syncWithFakeSession(
          client: _mockClient(requests, postStatus: 500),
          store: store,
          config: _fakeConfig);
      final result = await sync.syncNow();
      expect(result.status, SyncStatus.error);
      expect(result.isError, isTrue);
      expect(result.message, contains('master_categories'));
      expect(result.message, contains('500'));
    });
  });

  group('pull', () {
    test('baris remote baru masuk; bool true/false → 1/0; tanggal apa adanya', () async {
      final store = _FakeStore();
      final requests = <http.Request>[];
      final sync = syncWithFakeSession(
        client: _mockClient(requests, remote: {
          'master_units': [
            {'id': 'mu-9', 'name': 'Unit Baru', 'active': true, 'sort_order': 9, 'opening_balance': 1000, 'created_at': '2026-12-10T08:00:00.000'},
          ],
          'transactions': [
            _txRow(id: 'tx-r1', amount: 250000, updatedAt: '2026-12-10T09:00:00.000'),
          ],
        }),
        store: store,
        config: _fakeConfig,
      );
      final result = await sync.syncNow();

      expect(result.status, SyncStatus.success);
      expect(result.pushed, 0);
      expect(result.pulled, 2);
      final unit = await store.readRow('master_units', 'mu-9');
      expect(unit, isNotNull);
      expect(unit!['name'], 'Unit Baru');
      expect(unit['active'], 1); // true → 1
      expect(unit['created_at'], '2026-12-10T08:00:00.000');
      final tx = await store.readRow('transactions', 'tx-r1');
      expect(tx, isNotNull);
      expect(tx!['amount'], 250000);
      expect(tx['date'], '2026-12-10');
      expect(tx['is_seed'], 0); // false → 0
      // Status terakhir tercatat.
      final status = await sync.lastStatus();
      expect(status.lastSyncAt, isNotNull);
      expect(status.lastPushed, 0);
      expect(status.lastPulled, 2);
      expect(status.lastError, isNull);
    });

    test('transaksi lokal lebih baru TIDAK ditimpa; remote lebih baru diterapkan; master data lokal menang',
        () async {
      final store = _FakeStore();
      store.seed('transactions', [
        _txRow(id: 'tx-lama-menang', amount: 500000, updatedAt: '2026-12-10T10:00:00.000'),
        _txRow(id: 'tx-remote-menang', amount: 100000, updatedAt: '2026-12-09T10:00:00.000'),
        _txRow(id: 'tx-tanpa-updated-remote', amount: 300000, updatedAt: '2026-12-10T10:00:00.000'),
      ]);
      store.seed('master_units', [
        {'id': 'mu-1', 'name': 'Lokal', 'active': 1, 'sort_order': 1, 'opening_balance': 0, 'created_at': '2026-12-10T08:00:00.000'},
      ]);
      final requests = <http.Request>[];
      final remoteTxLama = _txRow(id: 'tx-lama-menang', amount: 999999, updatedAt: '2026-12-09T10:00:00.000');
      final remoteTxBaru = _txRow(id: 'tx-remote-menang', amount: 777000, updatedAt: '2026-12-10T12:00:00.000');
      final remoteTxTanpaUpdated = _txRow(id: 'tx-tanpa-updated-remote', amount: 888000, updatedAt: '2026-12-11T10:00:00.000')
        ..remove('updated_at');
      final remoteTxBaruSekali = _txRow(id: 'tx-baru', amount: 111000, updatedAt: '2026-12-10T09:00:00.000');
      final sync = syncWithFakeSession(
        client: _mockClient(requests, remote: {
          'transactions': [remoteTxLama, remoteTxBaru, remoteTxTanpaUpdated, remoteTxBaruSekali],
          'master_units': [
            {'id': 'mu-1', 'name': 'Remote', 'active': true, 'sort_order': 1, 'opening_balance': 0, 'created_at': '2026-12-10T08:00:00.000'},
          ],
        }),
        store: store,
        config: _fakeConfig,
      );
      final result = await sync.syncNow();

      expect(result.status, SyncStatus.success);
      // Hanya tx-remote-menang + tx-baru yang diterapkan.
      expect(result.pulled, 2);
      final txLama = await store.readRow('transactions', 'tx-lama-menang');
      expect(txLama!['amount'], 500000); // lokal lebih baru → menang
      final txBaru = await store.readRow('transactions', 'tx-remote-menang');
      expect(txBaru!['amount'], 777000); // remote lebih baru → diterapkan
      expect(txBaru['updated_at'], '2026-12-10T12:00:00.000');
      final txTanpa = await store.readRow('transactions', 'tx-tanpa-updated-remote');
      expect(txTanpa!['amount'], 300000); // remote tanpa updated_at → lokal menang
      expect(await store.readRow('transactions', 'tx-baru'), isNotNull);
      final unit = await store.readRow('master_units', 'mu-1');
      expect(unit!['name'], 'Lokal'); // master data: lokal selalu menang
    });
  });

  group('gagal jaringan', () {
    test('MockClient throw saat push → error, store utuh tidak berubah', () async {
      final store = _FakeStore();
      store.seed('master_categories', [
        {'id': 'cat-1', 'type': 'pemasukan', 'name': 'Donasi', 'active': 1, 'sort_order': 1, 'created_at': '2026-12-10T08:00:00.000'},
      ]);
      store.seed('transactions', [_txRow(id: 'tx-1', amount: 5000000, updatedAt: '2026-12-10T08:00:00.000')]);
      final before = store.snapshot();
      final requests = <http.Request>[];
      final sync = syncWithFakeSession(
          client: _mockClient(requests, throwOnRequest: true),
          store: store,
          config: _fakeConfig);
      final result = await sync.syncNow();
      expect(result.status, SyncStatus.error);
      expect(result.message, contains('master_categories'));
      expect(store.snapshot(), before);
      // syncInBackground tidak pernah throw; error tercatat di lastStatus.
      await sync.syncInBackground();
      final status = await sync.lastStatus();
      expect(status.lastError, contains('master_categories'));
    });

    test('MockClient throw saat pull → error, store utuh tidak berubah', () async {
      final store = _FakeStore();
      final before = store.snapshot();
      final requests = <http.Request>[];
      final sync = syncWithFakeSession(
          client: _mockClient(requests, throwOnGet: true),
          store: store,
          config: _fakeConfig);
      final result = await sync.syncNow();
      expect(result.status, SyncStatus.error);
      expect(result.message, contains('master_categories'));
      expect(store.snapshot(), before);
    });
  });

  group('konversi (fungsi murni)', () {
    test('toRemoteRow: bool 0/1 → false/true; tanggal & ISO apa adanya', () {
      final out = toRemoteRow({
        'id': 'x',
        'active': 1,
        'is_seed': 0,
        'date': '2026-12-10',
        'created_at': '2026-12-10T08:00:00.000',
        'amount': 5000,
        'note': null,
      }, {'active', 'is_seed'});
      expect(out['active'], isTrue);
      expect(out['is_seed'], isFalse);
      expect(out['date'], '2026-12-10');
      expect(out['created_at'], '2026-12-10T08:00:00.000');
      expect(out['amount'], 5000);
      expect(out['note'], isNull);
    });

    test('toLocalRow: bool true/false → 1/0; string ISO apa adanya', () {
      final out = toLocalRow({
        'id': 'x',
        'active': true,
        'is_seed': false,
        'date': '2026-12-10',
        'created_at': '2026-12-10T08:00:00.000Z',
      }, {'active', 'is_seed'});
      expect(out['active'], 1);
      expect(out['is_seed'], 0);
      expect(out['date'], '2026-12-10');
      expect(out['created_at'], '2026-12-10T08:00:00.000Z');
    });

    test('shouldApplyRemote: aturan konflik pull', () {
      const local = {'id': 't', 'updated_at': '2026-12-10T10:00:00.000'};
      // Belum ada lokal → terapkan (semua tabel).
      expect(shouldApplyRemote(table: 'master_units', local: null, remote: {'id': 'm'}), isTrue);
      expect(shouldApplyRemote(table: 'transactions', local: null, remote: {'id': 't'}), isTrue);
      // Tabel non-transaksi: lokal selalu menang.
      expect(shouldApplyRemote(table: 'master_units', local: {'id': 'm'}, remote: {'id': 'm'}), isFalse);
      expect(shouldApplyRemote(table: 'budgets', local: {'id': 'b'}, remote: {'id': 'b'}), isFalse);
      // Transaksi: remote lebih baru menang, lebih lama kalah.
      expect(shouldApplyRemote(table: 'transactions', local: local, remote: {'id': 't', 'updated_at': '2026-12-10T11:00:00.000'}), isTrue);
      expect(shouldApplyRemote(table: 'transactions', local: local, remote: {'id': 't', 'updated_at': '2026-12-10T09:00:00.000'}), isFalse);
      // Remote tanpa updated_at → lokal menang; lokal tanpa updated_at → remote menang.
      expect(shouldApplyRemote(table: 'transactions', local: local, remote: {'id': 't'}), isFalse);
      expect(shouldApplyRemote(table: 'transactions', local: {'id': 't'}, remote: {'id': 't', 'updated_at': '2026-12-10T09:00:00.000'}), isTrue);
      // updated_at tidak ter-parse → diperlakukan null → lokal menang.
      expect(shouldApplyRemote(table: 'transactions', local: local, remote: {'id': 't', 'updated_at': 'bukan-tanggal'}), isFalse);
    });
  });
}
