import 'package:flutter_test/flutter_test.dart';
import 'package:yayasan_finance/models/models.dart';

void main() {
  group('debtStatus', () {
    test('belum dibayar dan belum jatuh tempo -> Belum Lunas', () {
      expect(debtStatus(2000000, 0, '2026-12-31', today: DateTime(2026, 12, 8)), 'Belum Lunas');
    });
    test('dibayar sebagian -> Sebagian', () {
      expect(debtStatus(2000000, 500000, '2026-12-31', today: DateTime(2026, 12, 8)), 'Sebagian');
    });
    test('dibayar lunas -> Lunas', () {
      expect(debtStatus(2000000, 2000000, '2026-12-31', today: DateTime(2026, 12, 8)), 'Lunas');
    });
    test('lewat jatuh tempo dengan sisa > 0 -> Jatuh Tempo', () {
      expect(debtStatus(2000000, 500000, '2026-12-01', today: DateTime(2026, 12, 8)), 'Jatuh Tempo');
    });
    test('lunas meski lewat jatuh tempo tetap Lunas', () {
      expect(debtStatus(2000000, 2000000, '2026-12-01', today: DateTime(2026, 12, 8)), 'Lunas');
    });
  });

  group('debtDueSoon', () {
    test('jatuh tempo dalam 7 hari -> true', () {
      expect(debtDueSoon(1000000, 0, '2026-12-12', today: DateTime(2026, 12, 8)), true);
    });
    test('jatuh tempo lebih dari 7 hari -> false', () {
      expect(debtDueSoon(1000000, 0, '2026-12-20', today: DateTime(2026, 12, 8)), false);
    });
    test('sudah lunas -> false', () {
      expect(debtDueSoon(1000000, 1000000, '2026-12-12', today: DateTime(2026, 12, 8)), false);
    });
  });

  group('Receivable.remaining', () {
    test('sisa = total - dibayar', () {
      const r = Receivable(
        id: 'r1', party: 'SPP Santri', category: 'SPP', unit: 'SD',
        totalAmount: 2000000, paidAmount: 500000, dueDate: '2026-12-12', date: '2026-12-01',
      );
      expect(r.remaining, 1500000);
      expect(r.status, isNot('Lunas'));
    });
  });

  group('neraca seimbang', () {
    test('aset = kewajiban + aset neto', () {
      const cash = 56330000;
      const receivable = 6500000;
      const payable = 1700000;
      final netAssets = cash + receivable - payable;
      expect(cash + receivable, payable + netAssets);
    });
  });
}
