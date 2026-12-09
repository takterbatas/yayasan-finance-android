import 'package:shared_preferences/shared_preferences.dart';

/// Riwayat "Pencarian terakhir" (v1.2.0, desain pencarian & filter —
/// gambar acuan `search-filter-design.png` keadaan B).
///
/// Disimpan per layar (key berbeda) di SharedPreferences: maks 5 entri
/// terbaru, tanpa duplikat (banding tanpa peduli huruf besar/kecil),
/// tanpa entri kosong. Ditampilkan saat kolom pencarian fokus DAN kosong;
/// ketuk entri untuk memakai kembali kueri itu.
class RecentSearches {
  final String key;
  final int maxItems;
  const RecentSearches(this.key, {this.maxItems = 5});

  Future<List<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(key) ?? const [];
  }

  /// Simpan kueri (dipanggil saat submit keyboard / kolom kehilangan fokus
  /// dengan kueri tidak kosong). Kueri kosong diabaikan.
  Future<void> add(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(key, addTo(prefs.getStringList(key) ?? const [], q, maxItems: maxItems));
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  /// Logika murni (diuji): terbaru di depan, tanpa duplikat, maks [maxItems].
  static List<String> addTo(List<String> current, String query, {int maxItems = 5}) {
    final q = query.trim();
    if (q.isEmpty) return [...current];
    final next = [q, ...current.where((e) => e.toLowerCase() != q.toLowerCase())];
    return next.take(maxItems).toList();
  }
}
