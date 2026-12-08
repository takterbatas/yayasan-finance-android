import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme.dart';
import '../models/models.dart';

/// Chip status transaksi.
class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip(this.status, {super.key});
  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'draft' => ('Draft', AppColors.muted),
      'diajukan' => ('Diajukan', AppColors.warning),
      'disetujui' => ('Disetujui', AppColors.success),
      'ditolak' => ('Ditolak', AppColors.error),
      'dibatalkan' => ('Dibatalkan', AppColors.error),
      _ => (status, AppColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const EmptyState({super.key, required this.icon, required this.title, required this.subtitle});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: AppColors.muted.withOpacity(.5)),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
          ]),
        ),
      );
}

void showSnack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: error ? AppColors.error : AppColors.navy,
  ));
}

Future<bool?> confirmDialog(BuildContext context, String title, String body) => showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          ElevatedButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ya, Lanjutkan')),
        ],
      ),
    );

/// Input jumlah rupiah: hanya angka, diformat dengan titik ribuan saat mengetik.
class RupiahInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue(text: '');
    final n = int.tryParse(digits) ?? 0;
    final s = formatRp(n).replaceFirst('Rp ', '');
    return TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
  }
}

int parseRupiah(String text) => int.tryParse(text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

/// Grafik garis sederhana Pemasukan vs Pengeluaran (tanpa paket chart eksternal).
class LineChartWidget extends StatelessWidget {
  final List<({String label, int income, int expense})> data;
  const LineChartWidget({super.key, required this.data});
  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: const [
        _Legend(color: AppColors.teal, label: 'Pemasukan'),
        SizedBox(width: 16),
        _Legend(color: AppColors.primary, label: 'Pengeluaran'),
      ]),
      const SizedBox(height: 8),
      SizedBox(height: 150, child: CustomPaint(painter: _LineChartPainter(data), size: Size.infinite)),
      Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: data.map((d) => Text(d.label, style: const TextStyle(fontSize: 11, color: AppColors.muted))).toList()),
    ]);
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  const _Legend({required this.color, required this.label});
  @override
  Widget build(BuildContext context) => Row(children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ]);
}

class _LineChartPainter extends CustomPainter {
  final List<({String label, int income, int expense})> data;
  _LineChartPainter(this.data);
  @override
  void paint(Canvas canvas, Size size) {
    final maxV = data.fold<int>(1, (m, d) => [m, d.income, d.expense].reduce((a, b) => a > b ? a : b)).toDouble();
    final padX = 8.0, padTop = 8.0, padBottom = 6.0;
    final w = size.width - padX * 2;
    final h = size.height - padTop - padBottom;
    final grid = Paint()..color = AppColors.border..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = padTop + h * i / 3;
      canvas.drawLine(Offset(padX, y), Offset(size.width - padX, y), grid);
    }
    Offset pt(int i, int v) => Offset(padX + w * i / (data.length - 1), padTop + h * (1 - v / maxV));
    void drawLine(List<int> vals, Color color) {
      final paint = Paint()..color = color..strokeWidth = 2.5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
      final path = Path();
      for (var i = 0; i < vals.length; i++) {
        if (i == 0) path.moveTo(pt(i, vals[i]).dx, pt(i, vals[i]).dy);
        else path.lineTo(pt(i, vals[i]).dx, pt(i, vals[i]).dy);
      }
      canvas.drawPath(path, paint);
      final dot = Paint()..color = color;
      for (var i = 0; i < vals.length; i++) canvas.drawCircle(pt(i, vals[i]), 3.5, dot);
    }
    drawLine(data.map((d) => d.income).toList(), AppColors.teal);
    drawLine(data.map((d) => d.expense).toList(), AppColors.primary);
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Donat realisasi anggaran (tanpa paket chart eksternal).
class DonutWidget extends StatelessWidget {
  final double percent; // 0..100
  const DonutWidget({super.key, required this.percent});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 170, height: 170,
        child: Stack(alignment: Alignment.center, children: [
          CustomPaint(painter: _DonutPainter(percent.clamp(0, 100) / 100), size: const Size(170, 170)),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${percent.toStringAsFixed(0)}%', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.navy)),
            const Text('Realisasi\nAnggaran', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ]),
      );
}

class _DonutPainter extends CustomPainter {
  final double frac;
  _DonutPainter(this.frac);
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 10;
    final bg = Paint()..color = AppColors.border..style = PaintingStyle.stroke..strokeWidth = 22;
    canvas.drawCircle(center, r, bg);
    final fg = Paint()
      ..color = frac >= .9 ? AppColors.error : AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: r), -1.5708, 6.2832 * frac, false, fg);
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Palet warna kategori (dipakai donat layar + legenda, urutan tetap).
const categoryPalette = [
  AppColors.teal,
  AppColors.primary,
  Colors.orange,
  Colors.purple,
  AppColors.green,
  AppColors.error,
  Colors.amber,
  Colors.pink,
  Colors.cyan,
  Colors.brown,
];

/// Diagram batang Pemasukan vs Pengeluaran per bulan (CustomPaint, tanpa
/// paket chart eksternal). Batang dikelompokkan per bulan: teal = pemasukan,
/// biru = pengeluaran.
class MonthlyBarChartWidget extends StatelessWidget {
  final List<({String label, int income, int expense})> data;
  const MonthlyBarChartWidget({super.key, required this.data});
  @override
  Widget build(BuildContext context) {
    if (data.isEmpty || data.every((d) => d.income == 0 && d.expense == 0)) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text('Belum ada data grafik pada periode ini.', style: TextStyle(color: AppColors.muted)),
      );
    }
    return Column(children: [
      const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _Legend(color: AppColors.teal, label: 'Pemasukan'),
        SizedBox(width: 16),
        _Legend(color: AppColors.primary, label: 'Pengeluaran'),
      ]),
      const SizedBox(height: 8),
      SizedBox(height: 160, child: CustomPaint(painter: _MonthlyBarChartPainter(data), size: Size.infinite)),
      Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: data.map((d) => Text(d.label, style: const TextStyle(fontSize: 11, color: AppColors.muted))).toList()),
    ]);
  }
}

class _MonthlyBarChartPainter extends CustomPainter {
  final List<({String label, int income, int expense})> data;
  _MonthlyBarChartPainter(this.data);
  @override
  void paint(Canvas canvas, Size size) {
    final maxV = data.fold<int>(1, (m, d) => [m, d.income, d.expense].reduce((a, b) => a > b ? a : b)).toDouble();
    final grid = Paint()..color = AppColors.border..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = 8 + (size.height - 16) * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final groupW = size.width / data.length;
    final barW = (groupW * 0.32).clamp(6.0, 26.0);
    final h = size.height - 16;
    for (var i = 0; i < data.length; i++) {
      final cx = groupW * i + groupW / 2;
      final inH = h * data[i].income / maxV;
      final exH = h * data[i].expense / maxV;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(cx - barW - 1, 8 + h - inH, barW, inH), const Radius.circular(3)),
        Paint()..color = AppColors.teal,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(cx + 1, 8 + h - exH, barW, exH), const Radius.circular(3)),
        Paint()..color = AppColors.primary,
      );
    }
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Donat multi-irisan per kategori + legenda (nominal + %).
/// `rows` sudah diurut terbesar dulu; irisan dibatasi 5 terbesar + "Lainnya"
/// oleh pemanggil bila perlu (lihat topCategories di report_pdf.dart).
class CategoryDonutWidget extends StatelessWidget {
  final String title;
  final List<({String category, int amount, double percent})> rows;
  final int total;
  const CategoryDonutWidget({super.key, required this.title, required this.rows, required this.total});
  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty || total <= 0) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text('Tidak ada data pada periode ini.', style: TextStyle(color: AppColors.muted)),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Center(
        child: SizedBox(
          width: 150, height: 150,
          child: Stack(alignment: Alignment.center, children: [
            CustomPaint(painter: _CategoryDonutPainter(rows), size: const Size(150, 150)),
            Column(mainAxisSize: MainAxisSize.min, children: [
              Text(formatRp(total), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.navy)),
              const Text('Total', style: TextStyle(fontSize: 11, color: AppColors.muted)),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      ...rows.asMap().entries.map((e) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: categoryPalette[e.key % categoryPalette.length], shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Expanded(child: Text(e.value.category, style: const TextStyle(fontSize: 13))),
              Text('${e.value.percent.toStringAsFixed(1)}% • ${formatRp(e.value.amount)}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          )),
    ]);
  }
}

class _CategoryDonutPainter extends CustomPainter {
  final List<({String category, int amount, double percent})> rows;
  _CategoryDonutPainter(this.rows);
  @override
  void paint(Canvas canvas, Size size) {
    final total = rows.fold<int>(0, (a, r) => a + r.amount);
    if (total <= 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 12;
    var start = -1.5708;
    for (var i = 0; i < rows.length; i++) {
      final sweep = 6.2832 * rows[i].amount / total;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r),
        start, sweep, false,
        Paint()
          ..color = categoryPalette[i % categoryPalette.length]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 24,
      );
      start += sweep;
    }
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Kartu baris transaksi (dipakai Dashboard & daftar Transaksi).
class TxTile extends StatelessWidget {
  final Tx tx;
  const TxTile(this.tx, {super.key});
  @override
  Widget build(BuildContext context) {
    final isIn = tx.isIncome;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: (isIn ? AppColors.teal : AppColors.error).withOpacity(.12),
          child: Icon(isIn ? Icons.attach_money : Icons.money_off_outlined, color: isIn ? AppColors.teal : AppColors.error),
        ),
        title: Text(tx.category, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('${tx.party ?? ''} • ${formatTanggal(DateTime.parse(tx.date))}'),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(tx.signedAmount, style: TextStyle(fontWeight: FontWeight.w700, color: isIn ? AppColors.teal : AppColors.error)),
          StatusChip(tx.status),
        ]),
        onTap: () => Navigator.pushNamed(context, '/transaction-detail', arguments: tx.id),
      ),
    );
  }
}
