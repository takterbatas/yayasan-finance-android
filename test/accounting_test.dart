import 'package:flutter_test/flutter_test.dart';
import 'package:yayasan_finance/core/theme.dart';
import 'package:yayasan_finance/models/models.dart';

Tx _tx({required String type, required int amount}) => Tx(
      id: 't1', number: 'TRX-2025-0001', type: type, category: 'Donasi',
      unit: 'Pendidikan', amount: amount, paymentMethod: 'Transfer Bank',
      accountId: 'acc-bri', accountName: 'BRI', date: '2025-06-14',
      status: 'disetujui', createdBy: 'u1', createdByName: 'Ahmad',
    );

void main() {
  group('Double-entry: total debit HARUS sama dengan total kredit', () {
    test('jurnal pemasukan seimbang', () {
      final lines = journalFor(_tx(type: 'pemasukan', amount: 5000000));
      expect(isJournalBalanced(lines.map((l) => (debit: l.debit, credit: l.credit)).toList()), isTrue);
      expect(lines.fold<int>(0, (a, l) => a + l.debit), 5000000);
      expect(lines.fold<int>(0, (a, l) => a + l.credit), 5000000);
    });

    test('jurnal pengeluaran seimbang', () {
      final lines = journalFor(_tx(type: 'pengeluaran', amount: 750000));
      expect(isJournalBalanced(lines.map((l) => (debit: l.debit, credit: l.credit)).toList()), isTrue);
    });

    test('jurnal tidak seimbang ditolak', () {
      expect(isJournalBalanced([(debit: 100, credit: 0), (debit: 0, credit: 90)]), isFalse);
      expect(isJournalBalanced([(debit: 0, credit: 0)]), isFalse);
      expect(isJournalBalanced([(debit: -100, credit: 100)]), isFalse);
    });

    test('jurnal reversal membalik debit/kredit dan tetap seimbang', () {
      final orig = journalFor(_tx(type: 'pemasukan', amount: 1000000));
      final reversed = orig.map((l) => (debit: l.credit, credit: l.debit)).toList();
      expect(isJournalBalanced(reversed), isTrue);
    });
  });

  group('Aturan transisi status (approval workflow)', () {
    test('alur normal: draft -> diajukan -> disetujui', () {
      expect(canTransition('draft', 'diajukan'), isTrue);
      expect(canTransition('diajukan', 'disetujui'), isTrue);
    });
    test('transisi terlarang ditolak', () {
      expect(canTransition('draft', 'disetujui'), isFalse); // harus lewat diajukan
      expect(canTransition('disetujui', 'diajukan'), isFalse);
      expect(canTransition('disetujui', 'draft'), isFalse); // tidak bisa kembali ke draft
      expect(canTransition('dibatalkan', 'disetujui'), isFalse);
    });
    test('ditolak bisa diajukan ulang', () {
      expect(canTransition('ditolak', 'diajukan'), isTrue);
    });
    test('disetujui hanya bisa dibatalkan via reversal', () {
      expect(canTransition('disetujui', 'dibatalkan'), isTrue);
    });
  });

  group('Anggaran', () {
    test('sisa dan persen realisasi dihitung benar', () {
      const b = Budget(id: 'b1', unit: 'Semua', category: 'Semua Kategori', year: 2025, amount: 300000000, realized: 189420000);
      expect(b.remaining, 110580000);
      expect(b.percent, closeTo(63.14, 0.01));
      expect(b.over90, isFalse);
    });
    test('peringatan di atas 90 persen', () {
      const b = Budget(id: 'b1', unit: 'Semua', category: 'Semua Kategori', year: 2025, amount: 100000000, realized: 95000000);
      expect(b.over90, isTrue);
    });
  });

  group('Format rupiah', () {
    test('formatRp memakai titik ribuan', () {
      expect(formatRp(5000000), 'Rp 5.000.000');
      expect(formatRp(0), 'Rp 0');
    });
  });
}
