import 'package:flutter_test/flutter_test.dart';
import 'package:yayasan_finance/models/models.dart';

// Catatan: unitBalancesFromRows menerima baris yang SUDAH difilter ke
// transaksi Disetujui (filter status dilakukan di query database —
// lihat AppDb.unitBalances). Saldo awal rekening & saldo global
// (total + opening) dihitung di AppDb.unitBalances, bukan di sini.

void main() {
  group('unitBalancesFromRows', () {
    test('agregasi pemasukan − pengeluaran per unit', () {
      final rows = <({String unit, String type, int amount})>[
        (unit: 'MTs Al-Ihsan', type: 'pemasukan', amount: 1000000),
        (unit: 'MTs Al-Ihsan', type: 'pengeluaran', amount: 250000),
        (unit: 'MA Al-Ihsan', type: 'pemasukan', amount: 500000),
      ];
      final r = unitBalancesFromRows(rows, ['MTs Al-Ihsan', 'MA Al-Ihsan', 'Madin']);
      expect(r.map((u) => (u.unit, u.balance)).toList(), [
        ('MTs Al-Ihsan', 750000),
        ('MA Al-Ihsan', 500000),
        ('Madin', 0), // unit master bersaldo 0 tetap tampil
      ]);
      expect(r.map((u) => (u.unit, u.income, u.expense)).toList(), [
        ('MTs Al-Ihsan', 1000000, 250000),
        ('MA Al-Ihsan', 500000, 0),
        ('Madin', 0, 0),
      ]);
      // Total = jumlah saldo semua unit.
      expect(r.fold<int>(0, (a, b) => a + b.balance), 1250000);
    });

    test('unit lama dari transaksi (di luar master) tetap tampil, alfabetis', () {
      final rows = <({String unit, String type, int amount})>[
        (unit: 'Operasional', type: 'pengeluaran', amount: 100000),
        (unit: 'Pendidikan', type: 'pemasukan', amount: 200000),
      ];
      final r = unitBalancesFromRows(rows, ['MTs Al-Ihsan']);
      expect(r.map((u) => u.unit).toList(), ['MTs Al-Ihsan', 'Operasional', 'Pendidikan']);
      expect(r.fold<int>(0, (a, b) => a + b.balance), 100000);
    });

    test('transfer & reversal dihitung di saldo per unit; global bersih nol', () {
      final rows = <({String unit, String type, int amount})>[
        (unit: 'MTs Al-Ihsan', type: 'pemasukan', amount: 1000000),
        // Pindah saldo keluar MTs -> MA (2 kaki berpasangan).
        (unit: 'MTs Al-Ihsan', type: 'pengeluaran', amount: 300000),
        (unit: 'MA Al-Ihsan', type: 'pemasukan', amount: 300000),
        // Reversal kedua kaki (mengembalikan 300rb ke MTs).
        (unit: 'MTs Al-Ihsan', type: 'pemasukan', amount: 300000),
        (unit: 'MA Al-Ihsan', type: 'pengeluaran', amount: 300000),
      ];
      final r = unitBalancesFromRows(rows, ['MTs Al-Ihsan', 'MA Al-Ihsan']);
      expect(r.map((u) => (u.unit, u.balance)).toList(), [
        ('MTs Al-Ihsan', 1000000), // 1jt − 300rb + 300rb (reversal)
        ('MA Al-Ihsan', 0), // 300rb − 300rb (reversal)
      ]);
      expect(r.fold<int>(0, (a, b) => a + b.balance), 1000000);
    });

    test('saldo negatif dipertahankan (bukan dibulatkan ke 0)', () {
      final rows = <({String unit, String type, int amount})>[
        (unit: 'Operasional', type: 'pengeluaran', amount: 53670000),
      ];
      final r = unitBalancesFromRows(rows, []);
      expect(r.single.balance, -53670000);
    });

    test('tanpa transaksi: semua unit master tampil dengan 0', () {
      final r = unitBalancesFromRows([], ['MTs Al-Ihsan', 'MA Al-Ihsan']);
      expect(r.map((u) => (u.unit, u.balance)).toList(), [
        ('MTs Al-Ihsan', 0),
        ('MA Al-Ihsan', 0),
      ]);
    });
  });

  group('parser pasangan transfer', () {
    test('transferPairCode dari nomor transaksi', () {
      expect(transferPairCode('TRX-2026-0007'), 'PS-2026-0007');
    });

    test('transferPairCodeOf dari deskripsi', () {
      expect(transferPairCodeOf('[PS-2026-0007] Pindah saldo: MTs Al-Ihsan → MA Al-Ihsan'), 'PS-2026-0007');
      expect(transferPairCodeOf('[PS-2026-0007] Pindah saldo: MTs Al-Ihsan → MA Al-Ihsan — beli kertas'), 'PS-2026-0007');
      expect(transferPairCodeOf('Donasi dari wali santri'), isNull);
      expect(transferPairCodeOf(null), isNull);
    });

    test('transferPairUnitsOf dari deskripsi, dengan/tanpa keterangan', () {
      final u1 = transferPairUnitsOf('[PS-2026-0007] Pindah saldo: MTs Al-Ihsan → MA Al-Ihsan');
      expect(u1, isNotNull);
      expect(u1!.from, 'MTs Al-Ihsan');
      expect(u1.to, 'MA Al-Ihsan');
      final u2 = transferPairUnitsOf('[PS-2026-0007] Pindah saldo: MTs Al-Ihsan → MA Al-Ihsan — beli Kertas F4');
      expect(u2, isNotNull);
      expect(u2!.from, 'MTs Al-Ihsan');
      expect(u2.to, 'MA Al-Ihsan');
      expect(transferPairUnitsOf('Donasi dari wali santri'), isNull);
    });

    test('isInternalTransfer membedakan transfer & reversal transfer', () {
      expect(isInternalTransfer('Pindah Saldo'), isTrue);
      expect(isInternalTransfer('Reversal Pindah Saldo'), isTrue);
      expect(isInternalTransfer('Donasi'), isFalse);
      expect(isInternalTransfer('Reversal Donasi'), isFalse);
    });
  });
}
