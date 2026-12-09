# Standar Desain UI/UX Android — YaFi (dan aplikasi Android lain milik user)

Sumber: aturan yang diberikan user 2026-12-09. Standar utama: **Material Design 3 (Material You)** dari Google + Android Design Guidelines. Dokumen ini adalah acuan tetap untuk semua pekerjaan UI aplikasi Android (YaFi, Berkas Siswa, dsb.). Bila ada konflik dengan kebiasaan lama, dokumen ini yang menang.

## 1. Prinsip Dasar
- **Mobile First** — desain dimulai dari layar smartphone, bukan mengecilkan desain desktop.
- **One-Handed Usability** — fungsi utama mudah dijangkau dengan satu tangan.
- **Native Experience** — ikuti perilaku dan pola interaksi yang dikenal pengguna Android.
- **Adaptive Layout** — tampilan menyesuaikan smartphone, tablet, dan perangkat Android lain.

## 2. Standar Ukuran UI (dp untuk komponen, sp untuk teks)
| Komponen | Rekomendasi |
|---|---|
| Minimum touch target | 48 × 48 dp |
| Top App Bar | 64 dp atau sesuai varian |
| Bottom Navigation | 80 dp atau sesuai komponen |
| Button | Tinggi minimum 48 dp |
| Text Field | Tinggi sekitar 56 dp |
| Icon | 24 × 24 dp |
| Screen margin | 16–24 dp |
| Card radius | 12–16 dp |
| Jarak antar-komponen | 8–16 dp |

Ukuran akhir mengikuti komponen Material 3 dan kebutuhan layout.

## 3. Struktur Layout
- Status Bar: waktu, baterai, jaringan.
- Top App Bar: judul halaman dan tindakan penting.
- Main Content: informasi dan fitur utama.
- Bottom Navigation: perpindahan antar bagian utama.
- System Navigation: navigasi sistem Android.
- **Jangan menempatkan konten penting di bawah status bar atau tertutup navigation bar. Gunakan Window Insets yang benar.**

## 4. Navigasi
- **Bottom Navigation**: untuk 3–5 tujuan utama yang setara.
- **Navigation Drawer**: untuk aplikasi dengan banyak modul.
- **Top App Bar**: judul halaman, navigasi kembali, dan aksi.
- **Bottom Sheet**: tindakan tambahan atau pilihan kontekstual.
- Aturan: navigasi utama konsisten; tombol Back berperilaku benar; jangan mencampur terlalu banyak pola navigasi; jangan membuat setiap fitur menjadi menu utama; pertahankan posisi navigasi utama.

## 5. Aturan Komponen
| Komponen | Ketentuan |
|---|---|
| Button | Hierarki jelas dan touch target memadai |
| Card | Mengelompokkan informasi yang berkaitan |
| Text Field | Label, validasi, dan keyboard sesuai input |
| Dialog | Untuk keputusan yang memerlukan perhatian |
| Snackbar | Feedback singkat atas suatu tindakan |
| Bottom Sheet | Pilihan atau tindakan kontekstual |
| Switch | Mengubah pengaturan ON/OFF |
| Chip | Filter, kategori, atau status |
| FAB | Aksi utama yang kontekstual |

## 6. Typography (Material 3)
| Style | Ukuran referensi |
|---|---|
| Display Large | 57 sp |
| Headline Large | 32 sp |
| Headline Medium | 28 sp |
| Title Large | 22 sp |
| Title Medium | 16 sp |
| Body Large | 16 sp |
| Body Medium | 14 sp |
| Label Large | 14 sp |

- Jangan gunakan teks terlalu kecil. Dukung font scaling Android. Hindari teks terpotong. Gunakan font weight terukur. Pastikan kontras teks memadai.

## 7. Gesture dan Interaksi
| Interaksi | Perilaku |
|---|---|
| Tap | Memilih atau menjalankan tindakan |
| Long Press | Membuka tindakan kontekstual |
| Swipe | Menggeser konten |
| Scroll | Menjelajahi konten |
| Back Gesture | Kembali ke layar sebelumnya |
| Pull to Refresh | Memuat ulang data |
| Pinch | Zoom jika relevan |

Jangan membuat gesture sebagai satu-satunya cara menjalankan fungsi penting. Sediakan alternatif yang terlihat.

## 8. Aturan Khusus Perangkat (sering terlewat saat AI membuat aplikasi)
**A. Keyboard** — keyboard sesuai tipe input; field aktif tidak boleh tertutup keyboard; sediakan tombol Next dan Done bila relevan; gunakan autofill bila sesuai.
**B. Permission** — minta izin hanya saat fitur membutuhkan; jelaskan alasannya; jangan meminta seluruh permission saat pertama dibuka; tangani kondisi permission ditolak.
**C. System Integration** — status bar dan navigation bar; back gesture; share intent; deep link; clipboard; notifikasi; file picker; kamera dan galeri bila dibutuhkan.
**D. Lifecycle dan Kondisi Perangkat** — pertahankan input saat konfigurasi layar berubah; tangani aplikasi yang kembali dari background; tangani koneksi terputus; beri feedback saat sinkronisasi; hindari kehilangan data saat aplikasi dihentikan sistem.

## 9. Standar Visual yang Harus Dihindari vs Diterapkan
- **Hindari:** terlalu banyak warna, tombol kecil, informasi padat, hierarki tidak jelas.
- **Terapkan:** layout terstruktur, whitespace cukup, tipografi jelas, komponen konsisten.

## 10. Checklist Kualitas (audit tiap rilis)
- Layout: mobile-first; mendukung berbagai ukuran layar; Window Insets benar; tidak ada konten terpotong; mendukung portrait dan landscape bila diperlukan.
- Navigation: bottom navigation sesuai kebutuhan; back button berfungsi; back gesture berfungsi; navigasi konsisten.
- Visual: menggunakan sistem Material 3; touch target minimal 48 dp; typography menggunakan sp; warna konsisten; dark mode bila didukung.
- Interaction: keyboard tidak menutupi input; ada loading, error, empty, dan success state; dialog dan bottom sheet tepat guna; feedback untuk setiap tindakan penting.
- Android Integration: permission diminta sesuai kebutuhan; lifecycle ditangani; offline dan jaringan terputus ditangani; notifikasi dan deep link bila diperlukan; accessibility dan font scaling diperhatikan.

## 11. Referensi Resmi
- Material Design 3 — https://m3.material.io/
- Android Design — https://developer.android.com/design
- Jetpack Compose — https://developer.android.com/develop/ui/compose
- Android Architecture — https://developer.android.com/topic/architecture
- Android Accessibility — https://developer.android.com/guide/topics/ui/accessibility

## 12. Perbedaan Teknologi
Flutter (Dart, Material 3 Widgets, Flutter Engine) vs Kotlin (Jetpack Compose/Views, native). Prinsip UX tetap sama; yang berbeda adalah cara menerapkan komponen dan integrasi sistem operasi. YaFi memakai Flutter + Material 3 Widgets.

**Fondasi untuk aplikasi Android seperti Kelola Siswa, CBT, dan administrasi madrasah: Material 3 + Mobile First + Adaptive Layout + Accessibility + Native Android Interaction.**
