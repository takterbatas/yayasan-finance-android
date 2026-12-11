import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:yayasan_finance/data/local_notifications.dart';

/// Test v1.3.4 — notifikasi lokal sistem + pengingat harian Bendahara
/// (disetujui user 2026-12-10: "Ya, buatkan notifikasi lokal dulu" dan
/// "ingatkan bendahara setiap hari input transaksi... Pakai bahasa yg enak").
///
/// Pure Dart + fake notifier: plugin asli tidak pernah dipanggil di test.
/// Izin notifikasi dikendalikan lewat [LocalNotifications.testPermissionGranted].

/// Fake pengirim notifikasi sistem (menggantikan plugin asli).
class _FakeNotifier implements LocalNotifier {
  final shown = <({int id, String title, String body, String? payload})>[];
  final scheduled =
      <({int id, String title, String body, tz.TZDateTime at, String? payload})>[];
  final cancelled = <int>[];
  bool throwOnShow = false;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (throwOnShow) throw StateError('notifier rusak (test)');
    shown.add((id: id, title: title, body: body, payload: payload));
  }

  @override
  Future<void> scheduleDaily({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    String? payload,
  }) async {
    scheduled.add((
      id: id,
      title: title,
      body: body,
      at: scheduledDate,
      payload: payload
    ));
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeNotifier fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocalNotifications.resetForTest();
    fake = _FakeNotifier();
    LocalNotifications.testNotifier = fake;
    LocalNotifications.testPermissionGranted = true;
  });

  group('pemetaan hasil sinkronisasi', () {
    test('sukses menyebut terkirim/diterima + rute Pengaturan', () {
      final c = syncNotificationContent(
          success: true, pushed: 5, pulled: 3, shortMessage: '');
      expect(c.title, 'Sinkronisasi berhasil');
      expect(c.body, 'Terkirim: 5 • Diterima: 3.');
      expect(c.payload, '/settings');
    });

    test('gagal memakai pesan singkat + rute Pengaturan', () {
      final c = syncNotificationContent(
          success: false,
          pushed: 2,
          pulled: 0,
          shortMessage: 'Gagal terhubung ke server.');
      expect(c.title, 'Sinkronisasi gagal');
      expect(c.body, 'Gagal terhubung ke server.');
      expect(c.payload, '/settings');
    });

    test('pesan gagal yang panjang dipotong (maks 120 karakter)', () {
      final long = 'x' * 200;
      final c = syncNotificationContent(
          success: false, pushed: 0, pulled: 0, shortMessage: long);
      expect(c.body.length, lessThanOrEqualTo(120));
      expect(c.body.endsWith('…'), isTrue);
    });
  });

  group('pemetaan permintaan perubahan', () {
    test('diajukan: edit vs hapus beda judul', () {
      final edit = changeRequestSubmittedContent(
          action: 'edit',
          txNumber: 'TRX-1',
          byName: 'Siti',
          reason: 'Nominal salah ketik');
      expect(edit.title, contains('perubahan'));
      expect(edit.title, contains('TRX-1'));
      expect(edit.payload, '/change-requests');
      final hapus = changeRequestSubmittedContent(
          action: 'delete',
          txNumber: 'TRX-2',
          byName: 'Siti',
          reason: 'Duplikat');
      expect(hapus.title, contains('penghapusan'));
    });

    test('diputuskan: disetujui vs ditolak beda judul', () {
      final ok = changeRequestDecidedContent(
          action: 'edit',
          txNumber: 'TRX-1',
          approved: true,
          decidedByName: 'Admin',
          requestedByName: 'Siti');
      expect(ok.title, contains('disetujui'));
      expect(ok.body, contains('menyetujui'));
      final no = changeRequestDecidedContent(
          action: 'delete',
          txNumber: 'TRX-2',
          approved: false,
          decidedByName: 'Admin',
          requestedByName: 'Siti');
      expect(no.title, contains('ditolak'));
      expect(no.body, contains('menolak'));
    });
  });

  group('pengingat laporan bulanan', () {
    test('hanya minggu pertama bulan (tanggal 1-7)', () {
      expect(
          shouldShowMonthlyReminder(
              now: DateTime(2026, 12, 8), lastShownMonthKey: null),
          isFalse);
      expect(
          shouldShowMonthlyReminder(
              now: DateTime(2026, 12, 7), lastShownMonthKey: null),
          isTrue);
    });

    test('tidak tampil dua kali di bulan yang sama', () {
      expect(
          shouldShowMonthlyReminder(
              now: DateTime(2026, 12, 3), lastShownMonthKey: '2026-12'),
          isFalse);
      expect(
          shouldShowMonthlyReminder(
              now: DateTime(2026, 12, 3), lastShownMonthKey: '2026-11'),
          isTrue);
    });

    test('isi menyebut bulan lalu (Januari -> Desember tahun lalu)', () {
      final feb = monthlyReminderContent(now: DateTime(2026, 2, 3));
      expect(feb.body, contains('Januari 2026'));
      expect(feb.payload, '/reports');
      final jan = monthlyReminderContent(now: DateTime(2026, 1, 3));
      expect(jan.body, contains('Desember 2025'));
    });
  });

  group('pengiriman via fake notifier', () {
    test('hasil sinkron terkirim bila izin ada', () async {
      final sent = await LocalNotifications.showSyncResult(
          success: true, pushed: 62, pulled: 0, shortMessage: '');
      expect(sent, isTrue);
      expect(fake.shown, hasLength(1));
      expect(fake.shown.single.id, kNotifIdSync);
      expect(fake.shown.single.title, 'Sinkronisasi berhasil');
      expect(fake.shown.single.payload, '/settings');
    });

    test('diam bila izin belum diberikan', () async {
      LocalNotifications.testPermissionGranted = false;
      final sent = await LocalNotifications.showSyncResult(
          success: true, pushed: 1, pulled: 1, shortMessage: '');
      expect(sent, isFalse);
      expect(fake.shown, isEmpty);
    });

    test('tidak throw bila notifier rusak', () async {
      fake.throwOnShow = true;
      final sent = await LocalNotifications.showSyncResult(
          success: false, pushed: 0, pulled: 0, shortMessage: 'gagal');
      expect(sent, isFalse);
    });

    test('permintaan diajukan + diputuskan terkirim ke /change-requests',
        () async {
      await LocalNotifications.showChangeRequestSubmitted(
          action: 'edit', txNumber: 'TRX-9', byName: 'Siti', reason: 'Koreksi');
      await LocalNotifications.showChangeRequestDecided(
          action: 'edit',
          txNumber: 'TRX-9',
          approved: true,
          decidedByName: 'Admin',
          requestedByName: 'Siti');
      expect(fake.shown, hasLength(2));
      expect(fake.shown[0].payload, '/change-requests');
      expect(fake.shown[1].title, contains('disetujui'));
    });
  });

  group('pengingat harian Bendahara — fungsi murni', () {
    test('varian kalimat bergantian tiap hari', () {
      final d1 = dailyReminderBodyFor(DateTime(2026, 1, 1));
      final d2 = dailyReminderBodyFor(DateTime(2026, 1, 2));
      final d3 = dailyReminderBodyFor(DateTime(2026, 1, 3));
      final d4 = dailyReminderBodyFor(DateTime(2026, 1, 4));
      expect(d1, isNot(d2));
      expect(d2, isNot(d3));
      // 3 varian -> hari ke-4 kembali ke varian hari pertama.
      expect(d4, d1);
      // Semua varian sopan/menyemangati, bukan perintah kasar.
      for (final b in [d1, d2, d3]) {
        expect(b, isNot(contains('wajib')));
        expect(b, isNot(contains('segera!')));
      }
    });

    test('isi pengingat: judul + rute Tambah Transaksi', () {
      final c = dailyReminderContent(now: DateTime(2026, 12, 10, 7, 0));
      expect(c.title, 'Pengingat input transaksi');
      expect(c.body, isNotEmpty);
      expect(c.payload, '/transaction-form');
    });

    test('jam berikutnya: masih hari ini bila belum lewat', () {
      final next = nextDailyReminderTime(
          now: DateTime(2026, 12, 10, 7, 0), hour: 8, minute: 0);
      expect(next, DateTime(2026, 12, 10, 8, 0));
    });

    test('jam berikutnya: besok bila jam sudah lewat', () {
      final next = nextDailyReminderTime(
          now: DateTime(2026, 12, 10, 9, 30), hour: 8, minute: 0);
      expect(next, DateTime(2026, 12, 11, 8, 0));
    });

    test('hanya Bendahara + fitur aktif + izin ada yang dijadwalkan', () {
      expect(
          shouldScheduleDailyReminder(
              role: 'bendahara', enabled: true, permissionGranted: true),
          isTrue);
      expect(
          shouldScheduleDailyReminder(
              role: 'ketua', enabled: true, permissionGranted: true),
          isFalse);
      expect(
          shouldScheduleDailyReminder(
              role: 'super_admin', enabled: true, permissionGranted: true),
          isFalse);
      expect(
          shouldScheduleDailyReminder(
              role: null, enabled: true, permissionGranted: true),
          isFalse);
      expect(
          shouldScheduleDailyReminder(
              role: 'bendahara', enabled: false, permissionGranted: true),
          isFalse);
      expect(
          shouldScheduleDailyReminder(
              role: 'bendahara', enabled: true, permissionGranted: false),
          isFalse);
    });
  });

  group('pengingat harian Bendahara — penjadwalan', () {
    test('default pengaturan: aktif, 08:00', () async {
      final s = await LocalNotifications.dailyReminderSettings();
      expect(s.enabled, isTrue);
      expect(s.hour, 8);
      expect(s.minute, 0);
    });

    test('Bendahara dijadwalkan tiap hari 08:00', () async {
      final ok = await LocalNotifications.scheduleDailyReminder(
          role: 'bendahara', now: DateTime(2026, 12, 10, 7, 0));
      expect(ok, isTrue);
      expect(fake.scheduled, hasLength(1));
      final item = fake.scheduled.single;
      expect(item.id, kNotifIdDailyReminder);
      expect(item.title, 'Pengingat input transaksi');
      expect(item.payload, '/transaction-form');
      // Instan yang dijadwalkan = hari ini 08:00 (perbandingan instan,
      // bukan jam dinding — zona test bisa berbeda dengan zona perangkat).
      expect(item.at.millisecondsSinceEpoch,
          DateTime(2026, 12, 10, 8, 0).millisecondsSinceEpoch);
    });

    test('jam kustom dipakai saat dijadwalkan', () async {
      await LocalNotifications.setDailyReminderTime(9, 30);
      final ok = await LocalNotifications.scheduleDailyReminder(
          role: 'bendahara', now: DateTime(2026, 12, 10, 7, 0));
      expect(ok, isTrue);
      expect(fake.scheduled.single.at.millisecondsSinceEpoch,
          DateTime(2026, 12, 10, 9, 30).millisecondsSinceEpoch);
    });

    test('bukan Bendahara: tidak dijadwalkan, jadwal lama dibatalkan',
        () async {
      final ok = await LocalNotifications.scheduleDailyReminder(
          role: 'ketua', now: DateTime(2026, 12, 10, 7, 0));
      expect(ok, isFalse);
      expect(fake.scheduled, isEmpty);
      expect(fake.cancelled, contains(kNotifIdDailyReminder));
    });

    test('fitur dimatikan: tidak dijadwalkan', () async {
      await LocalNotifications.setDailyReminderEnabled(false);
      final ok = await LocalNotifications.scheduleDailyReminder(
          role: 'bendahara', now: DateTime(2026, 12, 10, 7, 0));
      expect(ok, isFalse);
      expect(fake.scheduled, isEmpty);
    });

    test('izin belum diberikan: tidak dijadwalkan', () async {
      LocalNotifications.testPermissionGranted = false;
      final ok = await LocalNotifications.scheduleDailyReminder(
          role: 'bendahara', now: DateTime(2026, 12, 10, 7, 0));
      expect(ok, isFalse);
      expect(fake.scheduled, isEmpty);
    });
  });

  group('rute tertunda dari ketukan notifikasi', () {
    test('rute di dalam aplikasi dianggap terbuka', () {
      expect(LocalNotifications.isUnlockedRoute('/home'), isTrue);
      expect(LocalNotifications.isUnlockedRoute('/settings'), isTrue);
      expect(LocalNotifications.isUnlockedRoute('/login'), isFalse);
      expect(LocalNotifications.isUnlockedRoute('/pin-unlock'), isFalse);
      expect(LocalNotifications.isUnlockedRoute('/'), isFalse);
      expect(LocalNotifications.isUnlockedRoute(null), isFalse);
    });

    test('consumePendingRoute mengembalikan lalu mengosongkan', () {
      LocalNotifications.pendingRoute = '/reports';
      expect(LocalNotifications.consumePendingRoute(), '/reports');
      expect(LocalNotifications.consumePendingRoute(), isNull);
    });
  });
}
