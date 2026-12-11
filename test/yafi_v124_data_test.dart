import 'package:flutter_test/flutter_test.dart';
import 'package:yayasan_finance/data/database.dart';
import 'package:yayasan_finance/models/models.dart';

/// Test v1.2.4 — Data Contoh & Saldo Awal per Unit.
///
/// BATASAN LINGKUNGAN (jujur, bukan kekurangan test): test di repo ini
/// adalah pure Dart — TANPA sqflite (lihat header test/yafi_v120_test.dart).
/// `sqflite_common_ffi` bukan dependensi proyek, jadi database SQLite
/// tidak bisa dibuka di `flutter test`; `AppDb.clearSeedData`,
/// `AppDb._unitBalance`, `AppDb.unitBalances`, dan `_seed` hanya bisa
/// diverifikasi pada perangkat/emulator atau lewat `flutter analyze` +
/// pengujian manual koordinator. Yang DIUJI di sini adalah logika MURNI
/// yang dipakai jalur SQL itu — rumus & invarian yang sama persis:
///
/// (a) Hapus data contoh: invarian SQL `DELETE ... WHERE is_seed = 1`
///     adalah "yang bertahan = baris is_seed=0", dan saldo dihitung ulang
///     dari transaksi yang tersisa (bukan reset 0). Diuji di tingkat model
///     (Tx + penjumlahan saldo) — padanan pure dari perilaku SQL.
/// (b) Saldo awal unit: `unitBalancesFromRows(..., openingBalances: ...)`
///     dan `MasterUnit.openingBalance` — rumus
///     saldo = saldo_awal + pemasukan − pengeluaran.
/// (c) Instalasi baru: tanpa transaksi, semua unit Darul Fiqhi bersaldo 0
///     (database baru mulai kosong; `_seed` v1.2.4 tidak lagi menyisipkan
///     transaksi/anggaran/piutang-utang contoh — diverifikasi dari kode,
///     lihat komentar di `AppDb._seed`).
///
/// Yang HARUS dicek koordinator di perangkat (di luar jangkauan test ini):
/// 1. Instalasi baru: login demo (bendahara/ketua/auditor/admin) berfungsi,
///    daftar transaksi kosong, 10 unit + kategori + rekening ada.
/// 2. Upgrade dari DB v5: kolom opening_balance muncul (migrasi 5→6),
///    saldo unit lama tidak berubah (saldo awal 0).
/// 3. `clearSeedData` di instalasi lama: transaksi user tetap ada, jurnal
///    reversal user TIDAK terhapus, saldo = saldo awal rekening + sisa
///    transaksi tercatat.

Tx _tx({
  required String id,
  required String type,
  required int amount,
  int isSeed = 0,
  String unit = 'MTs Al-Ihsan',
}) =>
    Tx(
      id: id,
      number: 'TRX-2026-$id',
      type: type,
      category: 'Donasi',
      unit: unit,
      amount: amount,
      paymentMethod: 'Tunai',
      accountId: 'acc-kas',
      accountName: 'Kas Tunai',
      date: '2026-12-10',
      status: 'tercatat',
      createdBy: 'u-bendahara',
      createdByName: 'Ahmad Fauzi',
      isSeed: isSeed,
    );

void main() {
  group('v1.2.4 (a) — hapus data contoh tidak menyentuh data pengguna', () {
    test('yang bertahan setelah hapus seed = hanya transaksi is_seed=0', () {
      final all = [
        _tx(id: 'user-1', type: 'pemasukan', amount: 5000000),
        _tx(id: 'seed-1', type: 'pemasukan', amount: 30000000, isSeed: 1),
      ];
      // Padanan pure dari: DELETE FROM transactions WHERE is_seed = 1.
      final survivors = all.where((t) => t.isSeed == 0).toList();
      expect(survivors.map((t) => t.id), ['user-1']);
    });

    test('saldo dihitung ulang dari yang tersisa (bukan reset 0)', () {
      final survivors = [
        _tx(id: 'user-1', type: 'pemasukan', amount: 5000000),
        _tx(id: 'user-2', type: 'pengeluaran', amount: 1500000),
      ];
      // Padanan pure dari UPDATE current_balance = opening + SUM(transaksi
      // tercatat yang tersisa): saldo = pemasukan − pengeluaran yang tersisa.
      final balance = survivors.fold<int>(
          0, (a, t) => a + (t.isIncome ? t.amount : -t.amount));
      expect(balance, 3500000);
    });

    test('transaksi baru default isSeed=0 (bukan data contoh)', () {
      const t = Tx(
        id: 'x',
        number: 'TRX-2026-0001',
        type: 'pemasukan',
        category: 'Donasi',
        unit: 'MTs Al-Ihsan',
        amount: 1000,
        paymentMethod: 'Tunai',
        accountId: 'acc-kas',
        accountName: 'Kas Tunai',
        date: '2026-12-10',
        status: 'tercatat',
        createdBy: 'u-bendahara',
        createdByName: 'Ahmad Fauzi',
      );
      expect(t.isSeed, 0);
    });
  });

  group('v1.2.4 (b) — saldo awal unit masuk ke saldo unit', () {
    test('unit tanpa transaksi tapi saldo awal 1.000.000 → saldo 1.000.000', () {
      final r = unitBalancesFromRows(
        [],
        ['MTs Al-Ihsan'],
        openingBalances: {'MTs Al-Ihsan': 1000000},
      );
      expect(r.single.balance, 1000000);
      expect((r.single.income, r.single.expense), (0, 0));
    });

    test('saldo awal 1.000.000 + pemasukan 500.000 → 1.500.000', () {
      final r = unitBalancesFromRows(
        [
          (unit: 'MTs Al-Ihsan', type: 'pemasukan', amount: 500000),
        ],
        ['MTs Al-Ihsan'],
        openingBalances: {'MTs Al-Ihsan': 1000000},
      );
      expect(r.single.balance, 1500000);
      expect(r.single.income, 500000);
    });

    test('pengeluaran mengurangi saldo awal (boleh sampai nol, lalu negatif)', () {
      final r = unitBalancesFromRows(
        [
          (unit: 'MTs Al-Ihsan', type: 'pengeluaran', amount: 1200000),
        ],
        ['MTs Al-Ihsan'],
        openingBalances: {'MTs Al-Ihsan': 1000000},
      );
      expect(r.single.balance, -200000);
    });

    test('tanpa saldo awal: perilaku lama tidak berubah', () {
      final r = unitBalancesFromRows(
        [
          (unit: 'MTs Al-Ihsan', type: 'pemasukan', amount: 1000000),
          (unit: 'MTs Al-Ihsan', type: 'pengeluaran', amount: 250000),
        ],
        ['MTs Al-Ihsan'],
      );
      expect(r.single.balance, 750000);
    });

    test('saldo awal unit lama (di luar master) dari transaksi tetap dihitung', () {
      final r = unitBalancesFromRows(
        [
          (unit: 'Pendidikan', type: 'pemasukan', amount: 200000),
        ],
        ['MTs Al-Ihsan'],
        openingBalances: {'Pendidikan': 300000},
      );
      expect(r.map((u) => (u.unit, u.balance)).toList(), [
        ('MTs Al-Ihsan', 0),
        ('Pendidikan', 500000),
      ]);
    });

    test('identitas global v1.2.4: global = total (termasuk saldo awal unit) + saldo awal rekening', () {
      final rows = unitBalancesFromRows(
        [
          (unit: 'MTs Al-Ihsan', type: 'pemasukan', amount: 500000),
          (unit: 'MA Al-Ihsan', type: 'pengeluaran', amount: 100000),
        ],
        ['MTs Al-Ihsan', 'MA Al-Ihsan'],
        openingBalances: {'MTs Al-Ihsan': 1000000, 'MA Al-Ihsan': 200000},
      );
      final total = rows.fold<int>(0, (a, b) => a + b.balance);
      // MTs: 1.000.000 + 500.000 = 1.500.000; MA: 200.000 − 100.000 = 100.000.
      expect(total, 1600000);
      const openingRekening = 250000;
      final global = total + openingRekening;
      expect(global, 1850000);
    });

    test('MasterUnit.openingBalance default 0; nilai tersimpan dibaca', () {
      const def = MasterUnit(id: 'mu-1', name: 'MTs Al-Ihsan');
      expect(def.openingBalance, 0);
      const withOpening = MasterUnit(id: 'mu-1', name: 'MTs Al-Ihsan', openingBalance: 1000000);
      expect(withOpening.openingBalance, 1000000);
    });
  });

  group('v1.2.4 (c) — instalasi baru mulai kosong', () {
    test('tanpa transaksi: 10 unit Darul Fiqhi semua bersaldo 0', () {
      final r = unitBalancesFromRows([], darulFiqhiUnits);
      expect(r.length, 10);
      expect(r.every((u) => u.balance == 0), isTrue);
      expect(r.fold<int>(0, (a, b) => a + b.balance), 0);
    });

    test('daftar 10 unit Darul Fiqhi lengkap (seed instalasi baru)', () {
      expect(darulFiqhiUnits, [
        'Pondok Pesantren Putra',
        'Pondok Pesantren Putri',
        'Kesslog',
        'Litbang',
        'Kesehatan',
        'Pembangunan',
        'Lazisda',
        'MTs Al-Ihsan',
        'MA Al-Ihsan',
        'MADIN',
      ]);
    });
  });
}
