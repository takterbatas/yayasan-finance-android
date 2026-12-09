import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme.dart';
import '../data/report_pdf.dart';
import '../models/models.dart';

/// Chip status transaksi (v1.1.0): hanya 'Tercatat' untuk transaksi baru.
/// 'Ditolak'/'Dibatalkan' hanya untuk data lama / reversal. Nilai lama
/// 'disetujui' (dari backup/migrasi) dipetakan ke Tercatat.
class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip(this.status, {super.key});
  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'tercatat' => ('Tercatat', AppColors.success),
      'disetujui' => ('Tercatat', AppColors.success), // nilai lama
      'ditolak' => ('Ditolak', AppColors.error),
      'dibatalkan' => ('Dibatalkan', AppColors.error),
      _ => (status, AppColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

/// Empty state yang dirancang (bukan teks polos): ikon besar + judul +
/// penjelasan + tombol aksi bila ada. Dipakai di semua layar.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  const EmptyState({super.key, required this.icon, required this.title, required this.subtitle, this.actionLabel, this.onAction});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 76, height: 76,
              decoration: BoxDecoration(color: AppColors.primary.withOpacity(.08), shape: BoxShape.circle),
              child: Icon(icon, size: 38, color: AppColors.primary.withOpacity(.65)),
            ),
            const SizedBox(height: 14),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.navy)),
            const SizedBox(height: 6),
            Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: AppColors.muted)),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(onPressed: onAction, icon: const Icon(Icons.arrow_forward, size: 16), label: Text(actionLabel!), style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48))),
            ],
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
/// Sumbu Y berlabel nilai ringkas (Rp 47 jt) supaya grafik bisa dibaca.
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
      Padding(
        padding: const EdgeInsets.only(left: 48, right: 8),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: data.map((d) => Text(d.label, style: const TextStyle(fontSize: 12, color: AppColors.muted))).toList()),
      ),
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
    final padLeft = 48.0, padX = 8.0, padTop = 8.0, padBottom = 6.0;
    final w = size.width - padLeft - padX;
    final h = size.height - padTop - padBottom;
    final grid = Paint()..color = AppColors.border..strokeWidth = 1;
    final labelStyle = const TextStyle(fontSize: 12, color: AppColors.muted);
    for (var i = 0; i <= 3; i++) {
      final y = padTop + h * i / 3;
      canvas.drawLine(Offset(padLeft, y), Offset(size.width - padX, y), grid);
      final tp = TextPainter(
        text: TextSpan(text: formatCompact((maxV * (3 - i) / 3).round()), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, (y - tp.height / 2).clamp(0.0, size.height - tp.height)));
    }
    Offset pt(int i, int v) => Offset(padLeft + w * i / (data.length - 1), padTop + h * (1 - v / maxV));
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
/// biru = pengeluaran. Sumbu Y berlabel nilai ringkas supaya grafik bisa
/// dibaca; saat tidak ada data tampil empty state yang dirancang.
class MonthlyBarChartWidget extends StatelessWidget {
  final List<({String label, int income, int expense})> data;
  final String? emptyActionLabel;
  final VoidCallback? onEmptyAction;
  const MonthlyBarChartWidget({super.key, required this.data, this.emptyActionLabel, this.onEmptyAction});
  @override
  Widget build(BuildContext context) {
    if (data.isEmpty || data.every((d) => d.income == 0 && d.expense == 0)) {
      return EmptyState(
        icon: Icons.bar_chart_outlined,
        title: 'Belum ada grafik',
        subtitle: 'Tidak ada transaksi yang tercatat pada periode ini, jadi belum ada yang bisa digambarkan.',
        actionLabel: emptyActionLabel,
        onAction: onEmptyAction,
      );
    }
    return Column(children: [
      const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _Legend(color: AppColors.teal, label: 'Pemasukan'),
        SizedBox(width: 16),
        _Legend(color: AppColors.primary, label: 'Pengeluaran'),
      ]),
      const SizedBox(height: 8),
      SizedBox(height: 180, child: CustomPaint(painter: _MonthlyBarChartPainter(data), size: Size.infinite)),
      Padding(
        padding: const EdgeInsets.only(left: 48, right: 8),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: data.map((d) => Text(d.label, style: const TextStyle(fontSize: 12, color: AppColors.muted))).toList()),
      ),
    ]);
  }
}

class _MonthlyBarChartPainter extends CustomPainter {
  final List<({String label, int income, int expense})> data;
  _MonthlyBarChartPainter(this.data);
  @override
  void paint(Canvas canvas, Size size) {
    final maxV = data.fold<int>(1, (m, d) => [m, d.income, d.expense].reduce((a, b) => a > b ? a : b)).toDouble();
    final padLeft = 48.0, padX = 8.0, padTop = 10.0, padBottom = 6.0;
    final h = size.height - padTop - padBottom;
    final grid = Paint()..color = AppColors.border..strokeWidth = 1;
    final labelStyle = const TextStyle(fontSize: 12, color: AppColors.muted);
    for (var i = 0; i <= 3; i++) {
      final y = padTop + h * i / 3;
      canvas.drawLine(Offset(padLeft, y), Offset(size.width - padX, y), grid);
      final tp = TextPainter(
        text: TextSpan(text: formatCompact((maxV * (3 - i) / 3).round()), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, (y - tp.height / 2).clamp(0.0, size.height - tp.height)));
    }
    final groupW = (size.width - padLeft - padX) / data.length;
    final barW = (groupW * 0.32).clamp(6.0, 26.0);
    for (var i = 0; i < data.length; i++) {
      final cx = padLeft + groupW * i + groupW / 2;
      final inH = h * data[i].income / maxV;
      final exH = h * data[i].expense / maxV;
      if (inH > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(cx - barW - 1, padTop + h - inH, barW, inH), const Radius.circular(3)),
          Paint()..color = AppColors.teal,
        );
      }
      if (exH > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(cx + 1, padTop + h - exH, barW, exH), const Radius.circular(3)),
          Paint()..color = AppColors.primary,
        );
      }
    }
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Donat multi-irisan per kategori + legenda (nominal + % + jumlah transaksi
/// + progress bar). `rows` sudah diurut terbesar dulu; irisan dibatasi 5
/// terbesar + "Lainnya" oleh pemanggil bila perlu (lihat topCategories di
/// report_pdf.dart). `counts` memetakan nama kategori ke jumlah transaksi.
class CategoryDonutWidget extends StatelessWidget {
  final String title;
  final List<({String category, int amount, double percent})> rows;
  final int total;
  final Map<String, int>? counts;
  /// Mode ringkas (v1.1.0): donat lebih kecil + legenda hanya nama & %,
  /// supaya dua donat bisa berdampingan di halaman Grafik tanpa scroll.
  final bool compact;
  const CategoryDonutWidget({super.key, required this.title, required this.rows, required this.total, this.counts, this.compact = false});
  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty || total <= 0) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const EmptyState(
          icon: Icons.pie_chart_outline,
          title: 'Tidak ada data kategori',
          subtitle: 'Belum ada transaksi pada kategori ini di periode yang dipilih.',
        ),
      ]);
    }
    final donutSize = compact ? 110.0 : 150.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Center(
        child: SizedBox(
          width: donutSize, height: donutSize,
          child: Stack(alignment: Alignment.center, children: [
            CustomPaint(painter: _CategoryDonutPainter(rows), size: Size(donutSize, donutSize)),
            Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(formatRp(total), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.navy)),
                ),
              ),
              const Text('Total', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      ...rows.asMap().entries.map((e) {
        final color = categoryPalette[e.key % categoryPalette.length];
        final n = counts?[e.value.category];
        if (compact) {
          // Legenda ringkas: nama + % saja (1 baris per kategori).
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Expanded(child: Text(e.value.category, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
              const SizedBox(width: 4),
              Text('${e.value.percent.toStringAsFixed(1)}%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(children: [
            Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.value.category, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  if (n != null) Text('$n transaksi', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(formatRp(e.value.amount), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                Text('${e.value.percent.toStringAsFixed(1)}%', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ]),
            ]),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (e.value.percent / 100).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: AppColors.border,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ]),
        );
      }),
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

/// Kartu ringkasan KPI ala referensi: latar tint warna jenisnya, ikon dalam
/// lingkaran, label kecil, angka BESAR dan jelas. `solid` = kartu navy penuh
/// (dipakai untuk Saldo) dengan teks putih.
class KpiCard extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final IconData icon;
  final String? caption;
  final bool solid;
  const KpiCard({super.key, required this.label, required this.value, required this.color, required this.icon, this.caption, this.solid = false});
  @override
  Widget build(BuildContext context) {
    final fg = solid ? Colors.white : AppColors.navy;
    final sub = solid ? Colors.white70 : AppColors.muted;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: solid ? AppColors.navy : color.withOpacity(.09),
        borderRadius: BorderRadius.circular(16),
        border: solid ? null : Border.all(color: color.withOpacity(.18)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 30, height: 30,
            decoration: BoxDecoration(color: solid ? Colors.white.withOpacity(.16) : color.withOpacity(.14), shape: BoxShape.circle),
            child: Icon(icon, size: 17, color: solid ? Colors.white : color),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: solid ? Colors.white : AppColors.muted))),
        ]),
        const SizedBox(height: 10),
        Text(formatRp(value), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: fg)),
        if (caption != null) ...[
          const SizedBox(height: 2),
          Text(caption!, style: TextStyle(fontSize: 12, color: sub)),
        ],
      ]),
    );
  }
}

/// Judul bagian bernomor ("1. Grafik") dengan aksen garis warna + subjudul.
/// Dipakai konsisten di layar Laporan (dan Dashboard bila perlu).
class SectionHeader extends StatelessWidget {
  final String number;
  final String title;
  final String? subtitle;
  const SectionHeader({super.key, required this.number, required this.title, this.subtitle});
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 4, height: 22, decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$number. $title', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.navy)),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
          ]),
        ),
      ]);
}

/// Kontrol segmen lebar penuh (2–3 pilihan) yang TIDAK PERNAH meluber:
/// setiap pilihan mendapat lebar yang sama. Dipakai untuk Ukuran kertas PDF.
class ChoiceSegment extends StatelessWidget {
  final List<String> options;
  final List<String> labels;
  final String selected;
  final ValueChanged<String> onChanged;
  const ChoiceSegment({super.key, required this.options, required this.labels, required this.selected, required this.onChanged});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(12), color: Colors.white),
        child: Row(children: [
          for (var i = 0; i < options.length; i++)
            Expanded(
              child: InkWell(
                onTap: () => onChanged(options[i]),
                borderRadius: BorderRadius.circular(11),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                  decoration: BoxDecoration(
                    color: selected == options[i] ? AppColors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Center(
                    child: Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: selected == options[i] ? Colors.white : AppColors.ink)),
                  ),
                ),
              ),
            ),
        ]),
      );
}
