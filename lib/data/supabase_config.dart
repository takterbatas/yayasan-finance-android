// Konfigurasi Supabase proyek 'yafi' (v1.2.5).
//
// URL + anon key proyek DISMATIKAN (hardcode) di file ini — anon key memang
// dirancang aman disematkan di aplikasi klien (PostgREST + RLS yang
// membatasi). JANGAN pernah menaruh service_role key di aplikasi.
//
// Menggantikan konfigurasi v1.2.4 yang disimpan di SharedPreferences:
// sejak v1.2.5 konfigurasi hanya ada di sini, supaya semua instalasi APK
// memakai database Supabase yang sama (Bendahara input, Ketua bisa lihat).
// Nilai-nilai ini HANYA boleh ada di file ini — jangan disalin ke file
// lain, test, atau laporan.

/// Nilai yang jelas-jelas BUKAN kredensial nyata (placeholder/contoh).
/// Dipakai validasi supaya placeholder tidak lolos sebagai konfigurasi.
const List<String> _placeholderFragments = [
  'contoh',
  'example',
  'placeholder',
  'xxx',
  'your-',
  'masukkan',
  'isi_',
  '<',
  '>',
];

bool _looksLikePlaceholder(String value) {
  final lower = value.toLowerCase();
  return _placeholderFragments.any(lower.contains);
}

String _trimTrailingSlashes(String url) =>
    url.trim().replaceAll(RegExp(r'/+$'), '');

/// Konfigurasi Supabase (Project URL + anon key) — API statis adalah
/// kontrak v1.2.5 yang dipakai [SupabaseSync] dan agen wiring UI.
class SupabaseConfig {
  /// Project URL proyek 'yafi'.
  static const String url = 'https://sqdrswfteyxdzawylpxm.supabase.co';

  /// Anon key (publishable key) proyek 'yafi'. BUKAN service_role key —
  /// service_role key TIDAK BOLEH masuk aplikasi.
  static const String anonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InNxZHJzd2Z0ZXl4ZHphd3lscHhtIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY4MzU0NDEsImV4cCI6MjExMjQxMTQ0MX0.qTEZn4lrgCIjoq4Y9XIru4Zu6b6p051O4pPkGRkMC5k';

  /// Konfigurasi lengkap & valid (URL + key lolos validasi).
  static bool get isConfigured => isValidUrl(url) && isValidAnonKey(anonKey);

  /// Validasi URL proyek (dipertahankan dari stub v1.2.4):
  /// - tidak kosong, tanpa spasi/placeholder;
  /// - harus https;
  /// - host harus berakhiran ".supabase.co" dengan sub-domain proyek yang
  ///   terisi (bukan sekadar "https://.supabase.co").
  static bool isValidUrl(String url) {
    final value = url.trim();
    if (value.isEmpty) return false;
    if (value.contains(' ') || _looksLikePlaceholder(value)) return false;
    if (!value.startsWith('https://')) return false;
    final afterScheme = value.substring('https://'.length);
    final host = afterScheme.split('/').first;
    if (!host.endsWith('.supabase.co')) return false;
    final projectRef = host.substring(0, host.length - '.supabase.co'.length);
    if (projectRef.isEmpty) return false;
    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(projectRef)) return false;
    return true;
  }

  /// Validasi anon key (dipertahankan dari stub v1.2.4):
  /// - tidak kosong, tanpa spasi/placeholder;
  /// - panjang minimal 20 karakter (anon key asli berupa JWT yang panjang;
  ///   nilai pendek seperti "xxx" atau "kunci" pasti placeholder).
  static bool isValidAnonKey(String key) {
    final value = key.trim();
    if (value.isEmpty) return false;
    if (value.contains(' ') || _looksLikePlaceholder(value)) return false;
    if (value.length < 20) return false;
    return true;
  }

  /// URL endpoint PostgREST untuk satu tabel, mis. untuk tabel
  /// "transactions": https://<ref>.supabase.co/rest/v1/transactions
  /// (fungsi murni — tidak menyentuh jaringan, bisa di-test).
  static String restUrl(String table) => '${_trimTrailingSlashes(url)}/rest/v1/$table';

  // ---- Tampilan instance (override / test) --------------------------------
  // Nama anggota instance SENGAJA berbeda dari anggota statis di atas
  // (Dart melarang satu nama dipakai statis sekaligus instance).
  // Dipakai [SupabaseSync] lewat parameter opsional `config`: default-nya
  // sama persis dengan nilai statis; test mengoper instance berisi URL/key
  // PALSU supaya tidak pernah menyentuh proyek nyata — termasuk instance
  // kosong/invalid untuk menguji jalur notConfigured.

  /// URL endpoint instance ini (default: [url] statis).
  final String endpointUrl;

  /// Anon key instance ini (default: [anonKey] statis).
  final String endpointKey;

  const SupabaseConfig({String? url, String? anonKey})
      : endpointUrl = url ?? SupabaseConfig.url,
        endpointKey = anonKey ?? SupabaseConfig.anonKey;

  /// URL proyek instance ini tanpa spasi & garis miring akhir.
  String get baseUrl => _trimTrailingSlashes(endpointUrl);

  /// Instance ini lengkap & valid.
  bool get isValid => isValidUrl(endpointUrl) && isValidAnonKey(endpointKey);

  /// URL endpoint PostgREST instance ini untuk satu tabel.
  String restUrlFor(String table) => '$baseUrl/rest/v1/$table';
}
