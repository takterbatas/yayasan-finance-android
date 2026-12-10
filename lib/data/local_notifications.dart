import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'notification_permission.dart';

/// Notifikasi lokal SISTEM (v1.3.4, diminta user 2026-12-10: "Ya, buatkan
/// notifikasi lokal dulu").
///
/// Muncul di bilah status HP walau aplikasi tertutup — berbeda dengan
/// notifikasi DALAM aplikasi (tabel `notifications` + layar Notifikasi)
/// yang hanya terlihat bila aplikasi dibuka. Keduanya dipakai bersama:
/// setiap pemicu di bawah JUGA dicatat ke tabel notifications (di tempat
/// pemicunya), jadi daftar dalam aplikasi tetap lengkap.
///
/// Prinsip (DESIGN_STANDARDS.md — izin hanya saat dibutuhkan):
/// - Izin POST_NOTIFICATIONS TIDAK PERNAH diminta di sini / otomatis.
///   Izin tetap hanya diminta saat pengguna mengetuk "Aktifkan notifikasi"
///   di layar Notifikasi (alur MethodChannel yang sudah ada sejak v1.2.6).
/// - Bila izin belum diberikan, [show] dilewati diam-diam (return false)
///   — aplikasi tetap jalan normal, notifikasi dalam aplikasi tetap dicatat.
/// - Semua method publik tidak pernah throw (try/catch di dalam) supaya
///   kegagalan notifikasi tidak pernah merusak alur utama (sinkron, input,
///   buka aplikasi).
///
/// Pemicu (semua lewat [show] di bawah):
/// - Hasil sinkronisasi ([showSyncResult]): berhasil (jumlah
///   terkirim/diterima) dan gagal (alasan singkat).
/// - Permintaan ubah/hapus transaksi masuk (Admin) dan hasilnya
///   (Bendahara pengaju) — [showChangeRequestSubmitted] /
///   [showChangeRequestDecided].
/// - Pengingat laporan bulanan ([maybeShowMonthlyReportReminder]):
///   SENGAJA tanpa penjadwalan alarm — dicek saat aplikasi dibuka di
///   minggu pertama bulan (lihat [shouldShowMonthlyReminder]). Alasannya:
///   penjadwalan eksak butuh izin alarm khusus (SCHEDULE_EXACT_ALARM)
///   yang berisiko ditolak/dibatasi di Android 12+; pengingat saat buka
///   aplikasi sudah cukup untuk pengingat bulanan.
///
/// Ketuk notifikasi membuka layar relevan lewat `payload` (nama rute):
/// sinkron → '/settings' (kartu Supabase), permintaan → '/change-requests',
/// pengingat laporan → '/reports'. Bila aplikasi masih di layar kunci /
/// login (sesi terkunci), rute TIDAK langsung dibuka — payload disimpan
/// sebagai [pendingRoute] dan dibuka oleh Beranda setelah pengguna lolos
/// kunci (lihat [consumePendingRoute]). Ini mencegah rute terlindungi
/// terbuka tanpa PIN.
///
/// Pengujian: pemetaan peristiwa → judul/isi/payload adalah fungsi murni
/// ([syncNotificationContent], [changeRequestSubmittedContent],
/// [changeRequestDecidedContent], [monthlyReminderContent],
/// [shouldShowMonthlyReminder]) di test/yafi_v134_test.dart. Pengiriman
/// memakai antarmuka [LocalNotifier] yang bisa diganti fake lewat
/// [testNotifier] + [testPermissionGranted] — plugin asli tidak pernah
/// dipanggil di test.

/// ID notifikasi sistem (stabil per jenis supaya notifikasi baru
/// menggantikan yang lama, bukan menumpuk).
const int kNotifIdSync = 1001;
const int kNotifIdChangeRequest = 1002;
const int kNotifIdMonthlyReminder = 1003;

/// ID notifikasi pengingat harian Bendahara (v1.3.4, stabil supaya jadwal
/// baru menggantikan yang lama).
const int kNotifIdDailyReminder = 1004;

/// ID notifikasi versi baru aplikasi (v1.3.6, stabil supaya notifikasi
/// versi baru menggantikan yang lama, bukan menumpuk).
const int kNotifIdAppUpdate = 1005;

/// Detail notifikasi Android yang dipakai semua notifikasi sistem
/// (channel + ikon lonceng putih).
const NotificationDetails kLocalNotificationDetails = NotificationDetails(
  android: AndroidNotificationDetails(
    'dafin_channel',
    'DaFin',
    channelDescription:
        'Notifikasi DaFin: hasil sinkronisasi, permintaan perubahan, pengingat laporan.',
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
    icon: 'ic_stat_dafin',
  ),
);

/// Kunci SharedPreferences pengingat harian Bendahara (v1.3.4).
const String kDailyReminderEnabledKey = 'yafi_daily_reminder_enabled';
const String kDailyReminderHourKey = 'yafi_daily_reminder_hour';
const String kDailyReminderMinuteKey = 'yafi_daily_reminder_minute';

/// Default pengingat harian: pukul 08:00 WIB.
const int kDailyReminderDefaultHour = 8;
const int kDailyReminderDefaultMinute = 0;

/// Rute saat pengingat harian diketuk: langsung ke Tambah Transaksi.
const String kDailyReminderRoute = '/transaction-form';

/// Varian kalimat pengingat harian — ramah dan menyemangati (diminta user
/// 2026-12-10: "Pakai bahasa yg enak lah"). Dipilih bergantian per hari.
const List<String> kDailyReminderBodies = [
  'Selamat pagi! Ada transaksi yang perlu dicatat hari ini? Yuk input pemasukan dan pengeluaran yayasan, biar pembukuan selalu rapi.',
  'Halo, Bendahara! Sudah mencatat transaksi hari ini? Sedikit waktu sekarang, laporan nanti jadi lebih mudah.',
  'Selamat pagi! Jangan lupa catat pemasukan dan pengeluaran yayasan hari ini, ya. Pembukuan rapi, hati tenang.',
];

/// Pilih varian kalimat pengingat berdasarkan hari (fungsi murni):
/// bergantian tiap hari dalam setahun.
String dailyReminderBodyFor(DateTime day) {
  final dayOfYear = day.difference(DateTime(day.year, 1, 1)).inDays;
  return kDailyReminderBodies[dayOfYear % kDailyReminderBodies.length];
}

/// Isi pengingat harian (fungsi murni).
NotificationContent dailyReminderContent({required DateTime now}) => (
      title: 'Pengingat input transaksi',
      body: dailyReminderBodyFor(now),
      payload: kDailyReminderRoute,
    );

/// Jam berikutnya untuk pengingat harian (fungsi murni): hari ini pukul
/// hour:minute bila masih di depan, bila tidak besok.
DateTime nextDailyReminderTime(
    {required DateTime now, required int hour, required int minute}) {
  final today = DateTime(now.year, now.month, now.day, hour, minute);
  return today.isAfter(now) ? today : today.add(const Duration(days: 1));
}

/// Apakah pengingat harian boleh dijadwalkan (fungsi murni): fitur aktif,
/// izin ada, DAN peran pengguna adalah Bendahara.
bool shouldScheduleDailyReminder(
        {required String? role,
        required bool enabled,
        required bool permissionGranted}) =>
    enabled && permissionGranted && role == 'bendahara';

/// Isi satu notifikasi sistem (judul + isi + rute tujuan saat diketuk).
typedef NotificationContent = ({String title, String body, String payload});

/// Nama bulan Indonesia (dipakai pengingat laporan; tanpa intl supaya
/// tidak butuh initializeDateFormatting).
const List<String> kIndonesianMonths = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];

String _short(String s, int max) =>
    s.length <= max ? s : '${s.substring(0, max - 1)}…';

/// Pemetaan hasil sinkronisasi → isi notifikasi (fungsi murni).
NotificationContent syncNotificationContent({
  required bool success,
  required int pushed,
  required int pulled,
  required String shortMessage,
}) {
  if (success) {
    return (
      title: 'Sinkronisasi berhasil',
      body: 'Terkirim: $pushed • Diterima: $pulled.',
      payload: '/settings',
    );
  }
  return (
    title: 'Sinkronisasi gagal',
    body: _short(shortMessage, 120),
    payload: '/settings',
  );
}

/// Pemetaan permintaan ubah/hapus baru → isi notifikasi (fungsi murni).
NotificationContent changeRequestSubmittedContent({
  required String action,
  required String txNumber,
  required String byName,
  required String reason,
}) {
  final kind = action == 'edit' ? 'perubahan' : 'penghapusan';
  return (
    title: 'Permintaan $kind $txNumber',
    body: _short('$byName mengajukan $kind transaksi $txNumber. Alasan: $reason', 200),
    payload: '/change-requests',
  );
}

/// Pemetaan hasil keputusan permintaan → isi notifikasi (fungsi murni).
NotificationContent changeRequestDecidedContent({
  required String action,
  required String txNumber,
  required bool approved,
  required String decidedByName,
  required String requestedByName,
}) {
  final kind = action == 'edit' ? 'perubahan' : 'penghapusan';
  final verdict = approved ? 'disetujui' : 'ditolak';
  return (
    title: 'Permintaan $kind $txNumber $verdict',
    body: _short(
        'Admin $decidedByName ${approved ? 'menyetujui' : 'menolak'} permintaan $kind transaksi $txNumber dari $requestedByName.',
        200),
    payload: '/change-requests',
  );
}

/// Kunci bulan "yyyy-MM" (fungsi murni).
String monthKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

/// Apakah pengingat laporan bulanan perlu tampil saat aplikasi dibuka
/// (fungsi murni): hanya di minggu pertama bulan (tanggal 1–7) dan belum
/// pernah tampil di bulan ini.
bool shouldShowMonthlyReminder({
  required DateTime now,
  required String? lastShownMonthKey,
}) {
  if (now.day > 7) return false;
  return lastShownMonthKey != monthKey(now);
}

/// Isi pengingat laporan bulanan (fungsi murni): laporan bulan LALU yang
/// sudah lengkap dan siap dibuat/dicetak.
NotificationContent monthlyReminderContent({required DateTime now}) {
  final prev = now.month == 1
      ? DateTime(now.year - 1, 12)
      : DateTime(now.year, now.month - 1);
  final name = '${kIndonesianMonths[prev.month - 1]} ${prev.year}';
  return (
    title: 'Laporan bulanan siap dibuat',
    body: 'Laporan $name sudah bisa dibuat dan dicetak dari menu Laporan.',
    payload: '/reports',
  );
}

/// Isi notifikasi versi baru aplikasi (v1.3.6, fungsi murni): pesan Admin
/// dipakai bila ada, bila tidak pakai ajakan standar. Ketuk → Beranda
/// (spanduk update sudah di sana).
NotificationContent appUpdateNotificationContent({
  required String latestVersion,
  String? message,
}) {
  final body = (message != null && message.trim().isNotEmpty)
      ? _short(message.trim(), 120)
      : 'Ketuk untuk memperbarui DaFin ke versi $latestVersion.';
  return (
    title: 'Versi baru DaFin $latestVersion tersedia',
    body: body,
    payload: '/home',
  );
}

/// Antarmuka pengirim notifikasi sistem (bisa diganti fake di test).
abstract class LocalNotifier {
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  });

  /// Jadwalkan notifikasi harian berulang pada jam tertentu (dipakai
  /// pengingat harian Bendahara).
  Future<void> scheduleDaily({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    String? payload,
  });

  /// Batalkan satu notifikasi terjadwal.
  Future<void> cancel(int id);
}

/// Pengirim sungguhan via plugin flutter_local_notifications.
class SystemLocalNotifier implements LocalNotifier {
  SystemLocalNotifier(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await _plugin.show(id: id, title: title, body: body, notificationDetails: kLocalNotificationDetails, payload: payload);
  }

  @override
  Future<void> scheduleDaily({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    String? payload,
  }) async {
    // INEXACT: tidak butuh izin exact-alarm (SCHEDULE_EXACT_ALARM);
    // keterlambatan beberapa menit tidak masalah untuk pengingat.
    // matchDateTimeComponents.time = berulang tiap hari pada jam itu.
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: kLocalNotificationDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    await _plugin.cancel(id: id);
  }
}

/// Layanan notifikasi lokal sistem (statis, dipakai dari main, splash,
/// sync, dan database).
class LocalNotifications {
  LocalNotifications._();

  /// NavigatorKey aplikasi — dipasang di MaterialApp (main.dart) supaya
  /// ketukan notifikasi bisa membuka rute dari luar widget.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// Observer rute — dipasang di MaterialApp supaya layanan tahu rute
  /// yang sedang tampil (untuk keputusan aman saat notifikasi diketuk).
  static final NavigatorObserver routeObserver =
      _LocalNotificationsRouteObserver();

  /// Rute yang sedang tampil (diperbarui observer; null bila belum ada).
  static String? currentRouteName;

  /// Rute tertunda dari ketukan notifikasi saat sesi masih terkunci /
  /// aplikasi baru diluncurkan — dibuka Beranda setelah lolos kunci.
  static String? pendingRoute;

  /// Ambil + kosongkan rute tertunda (dipakai Beranda).
  static String? consumePendingRoute() {
    final route = pendingRoute;
    pendingRoute = null;
    return route;
  }

  /// Rute yang dianggap "sudah di dalam aplikasi" (pengguna sudah lolos
  /// kunci) — ketukan notifikasi boleh langsung membuka rute tujuan.
  /// Rute kunci/login TIDAK ada di sini.
  static bool isUnlockedRoute(String? route) =>
      route != null &&
      route != '/' &&
      route != '/login' &&
      route != '/pin-unlock';

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static LocalNotifier? _testNotifier;

  /// Ganti pengirim dengan fake (hanya untuk test). null = kembali ke
  /// pengirim sistem sungguhan.
  static set testNotifier(LocalNotifier? notifier) {
    _testNotifier = notifier;
  }

  /// Bila diisi (hanya untuk test), pemeriksaan izin asli dilewati dan
  /// nilai ini dipakai. null = periksa izin sungguhan.
  static bool? testPermissionGranted;

  /// Reset semua status test (dipakai antar-test).
  static void resetForTest() {
    _testNotifier = null;
    testPermissionGranted = null;
    pendingRoute = null;
    currentRouteName = null;
    _tzReady = false;
  }

  static LocalNotifier get _notifier =>
      _testNotifier ?? SystemLocalNotifier(_plugin);

  static bool _initialized = false;
  static bool _tzReady = false;

  /// Siapkan zona waktu lokal untuk penjadwalan (pengingat harian).
  /// Zona di-hardcode Asia/Jakarta (WIB) — sesuai permintaan user
  /// ("default 08:00 WIB") dan lokasi yayasan di Lamongan. Alasan
  /// teknis: paket pembaca zona HP SENGAJA tidak
  /// dipakai karena buildscript Android-nya masih AGP 7.3.0 + Kotlin
  /// 1.7.10 dan dicurigai merusak Build APK di Gradle 8.7 (run pertama
  /// v1.3.4 gagal di langkah build). Konsekuensi jujur: bila HP dipakai
  /// di luar WIB (WITA/WIT), pengingat tetap berbunyi pukul 08:00 WIB.
  /// Tidak pernah throw.
  static Future<void> _ensureTimeZone() async {
    if (_tzReady) return;
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
      _tzReady = true;
    } catch (_) {
      // Zona waktu tidak tersedia — jadwal harian memakai tz.local
      // apa adanya; show() tetap aman karena tidak memakai tz.
    }
  }

  /// Inisialisasi plugin saat aplikasi mulai (main.dart). Tidak pernah
  /// throw; tidak meminta izin apa pun. Mengembalikan true bila plugin
  /// berhasil diinisialisasi.
  static Future<bool> init() async {
    if (_initialized) return true;
    try {
      final ok = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_dafin'),
        ),
        onDidReceiveNotificationResponse: _handleTap,
      );
      // Ketuk notifikasi saat aplikasi mati total: Android meluncurkan
      // aplikasi; payload dibaca di sini dan disimpan sebagai pending
      // (dibuka Beranda setelah lolos kunci).
      try {
        final launch = await _plugin.getNotificationAppLaunchDetails();
        final payload = launch?.notificationResponse?.payload;
        if (launch?.didNotificationLaunchApp == true &&
            payload != null &&
            payload.isNotEmpty) {
          pendingRoute = payload;
        }
      } catch (_) {
        // Detail peluncuran tidak tersedia — abaikan, aplikasi tetap jalan.
      }
      _initialized = ok ?? false;
      return _initialized;
    } catch (_) {
      return false;
    }
  }

  /// Apakah notifikasi sistem boleh dikirim sekarang (izin diberikan).
  /// Bila channel izin tidak tersedia (mis. di test) → false.
  static Future<bool> _canShow() async {
    if (testPermissionGranted != null) return testPermissionGranted!;
    try {
      return await NotificationPermission.status() ==
          NotificationPermissionStatus.granted;
    } catch (_) {
      return false;
    }
  }

  /// Tampilkan satu notifikasi sistem. Mengembalikan true bila terkirim;
  /// false bila izin belum ada / plugin gagal. Tidak pernah throw.
  static Future<bool> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    try {
      if (!await _canShow()) return false;
      await _notifier.show(id: id, title: title, body: body, payload: payload);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Notifikasi hasil sinkronisasi (dipanggil dari SupabaseSync).
  static Future<bool> showSyncResult({
    required bool success,
    required int pushed,
    required int pulled,
    required String shortMessage,
  }) async {
    final c = syncNotificationContent(
      success: success,
      pushed: pushed,
      pulled: pulled,
      shortMessage: shortMessage,
    );
    return show(
        id: kNotifIdSync, title: c.title, body: c.body, payload: c.payload);
  }

  /// Notifikasi permintaan ubah/hapus baru (dipanggil dari database).
  static Future<bool> showChangeRequestSubmitted({
    required String action,
    required String txNumber,
    required String byName,
    required String reason,
  }) async {
    final c = changeRequestSubmittedContent(
      action: action,
      txNumber: txNumber,
      byName: byName,
      reason: reason,
    );
    return show(
        id: kNotifIdChangeRequest,
        title: c.title,
        body: c.body,
        payload: c.payload);
  }

  /// Notifikasi hasil keputusan permintaan (dipanggil dari database).
  static Future<bool> showChangeRequestDecided({
    required String action,
    required String txNumber,
    required bool approved,
    required String decidedByName,
    required String requestedByName,
  }) async {
    final c = changeRequestDecidedContent(
      action: action,
      txNumber: txNumber,
      approved: approved,
      decidedByName: decidedByName,
      requestedByName: requestedByName,
    );
    return show(
        id: kNotifIdChangeRequest,
        title: c.title,
        body: c.body,
        payload: c.payload);
  }

  /// Notifikasi versi baru aplikasi (v1.3.6): dikirim SEKALI per versi
  /// (AppState memastikan via kunci `yafi_update_notified_version`).
  /// Ketuk → Beranda (spanduk update sudah di sana).
  static Future<bool> showAppUpdate({
    required String latestVersion,
    String? message,
  }) async {
    final c = appUpdateNotificationContent(
        latestVersion: latestVersion, message: message);
    return show(
        id: kNotifIdAppUpdate, title: c.title, body: c.body, payload: c.payload);
  }

  /// Kunci SharedPreferences: bulan terakhir pengingat tampil ("yyyy-MM").
  static const String kMonthlyReminderKey = 'yafi_monthly_reminder_last';

  /// Pengingat laporan bulanan saat aplikasi dibuka (dipanggil dari
  /// splash, fire-and-forget). Hanya tampil sekali per bulan di minggu
  /// pertama; bulan ditandai SUDAH diingatkan hanya bila notifikasi
  /// sistem benar-benar terkirim (izin ada) — bila izin belum ada, dicoba
  /// lagi saat buka berikutnya. Mengembalikan true bila terkirim.
  /// Tidak pernah throw.
  static Future<bool> maybeShowMonthlyReportReminder({DateTime? now}) async {
    try {
      final current = now ?? DateTime.now();
      final prefs = await SharedPreferences.getInstance();
      final lastShown = prefs.getString(kMonthlyReminderKey);
      if (!shouldShowMonthlyReminder(now: current, lastShownMonthKey: lastShown)) {
        return false;
      }
      final c = monthlyReminderContent(now: current);
      final shown = await show(
          id: kNotifIdMonthlyReminder,
          title: c.title,
          body: c.body,
          payload: c.payload);
      if (shown) {
        await prefs.setString(kMonthlyReminderKey, monthKey(current));
      }
      return shown;
    } catch (_) {
      return false;
    }
  }

  // ================= PENGINGAT HARIAN BENDAHARA (v1.3.4) =================

  /// Baca pengaturan pengingat harian (default: aktif, 08:00).
  static Future<({bool enabled, int hour, int minute})>
      dailyReminderSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      enabled: prefs.getBool(kDailyReminderEnabledKey) ?? true,
      hour: prefs.getInt(kDailyReminderHourKey) ?? kDailyReminderDefaultHour,
      minute:
          prefs.getInt(kDailyReminderMinuteKey) ?? kDailyReminderDefaultMinute,
    );
  }

  /// Simpan on/off pengingat harian.
  static Future<void> setDailyReminderEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kDailyReminderEnabledKey, value);
  }

  /// Simpan jam pengingat harian.
  static Future<void> setDailyReminderTime(int hour, int minute) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(kDailyReminderHourKey, hour);
    await prefs.setInt(kDailyReminderMinuteKey, minute);
  }

  /// Jadwalkan (ulang) pengingat harian Bendahara. Dipanggil setiap kali
  /// aplikasi dibuka (Android menghapus jadwal saat HP restart) dan setiap
  /// kali pengaturannya diubah. Bila peran bukan Bendahara / fitur mati /
  /// izin belum ada, jadwal lama dibatalkan dan false dikembalikan.
  /// Mengembalikan true bila berhasil dijadwalkan. Tidak pernah throw.
  static Future<bool> scheduleDailyReminder(
      {required String? role, DateTime? now}) async {
    try {
      final settings = await dailyReminderSettings();
      final permissionGranted = await _canShow();
      if (!shouldScheduleDailyReminder(
          role: role,
          enabled: settings.enabled,
          permissionGranted: permissionGranted)) {
        await cancelDailyReminder();
        return false;
      }
      await _ensureTimeZone();
      final current = now ?? DateTime.now();
      final next = nextDailyReminderTime(
          now: current, hour: settings.hour, minute: settings.minute);
      final c = dailyReminderContent(now: current);
      await _notifier.scheduleDaily(
        id: kNotifIdDailyReminder,
        title: c.title,
        body: c.body,
        scheduledDate: tz.TZDateTime.from(next, tz.local),
        payload: c.payload,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Batalkan pengingat harian yang terjadwal. Tidak pernah throw.
  static Future<void> cancelDailyReminder() async {
    try {
      await _notifier.cancel(kNotifIdDailyReminder);
    } catch (_) {}
  }

  /// Ketukan notifikasi: buka rute tujuan bila aplikasi sudah di dalam
  /// (lolos kunci); bila masih di layar kunci/login atau aplikasi baru
  /// diluncurkan, simpan sebagai pending (dibuka Beranda setelah lolos
  /// kunci). Tidak pernah throw.
  static void _handleTap(NotificationResponse response) {
    try {
      final payload = response.payload;
      if (payload == null || payload.isEmpty) return;
      if (isUnlockedRoute(currentRouteName)) {
        try {
          navigatorKey.currentState?.pushNamed(payload);
          return;
        } catch (_) {
          // Navigasi langsung gagal — simpan sebagai pending.
        }
      }
      pendingRoute = payload;
    } catch (_) {
      // Ketukan tidak boleh crash aplikasi.
    }
  }
}

/// Observer rute untuk [LocalNotifications]: mencatat rute yang sedang
/// tampil supaya ketukan notifikasi tahu apakah sesi sudah terbuka.
class _LocalNotificationsRouteObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    LocalNotifications.currentRouteName = route.settings.name;
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    LocalNotifications.currentRouteName = previousRoute?.settings.name;
    super.didPop(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    LocalNotifications.currentRouteName = newRoute?.settings.name;
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }
}
