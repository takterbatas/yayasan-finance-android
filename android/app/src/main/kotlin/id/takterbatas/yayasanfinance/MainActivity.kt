package id.takterbatas.yayasanfinance

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

// v1.2.3: HARUS FlutterFragmentActivity, BUKAN FlutterActivity.
// local_auth_android membutuhkan FragmentActivity untuk menampilkan
// BiometricPrompt; dengan FlutterActivity, authenticate() selalu melempar
// PlatformException 'no_fragment_activity' dan sidik jari tidak pernah
// bisa diaktifkan — itu akar kegagalan sejak v1.0.0.
//
// v1.2.6: channel izin notifikasi sistem (POST_NOTIFICATIONS, Android 13+).
// Sengaja MethodChannel kecil di sini, BUKAN paket permission_handler:
// permission_handler ^13.0.2 menarik permission_handler_android 14.1.1
// yang memakai blok Gradle `kotlin { compilerOptions { jvmTarget } }`
// (butuh Kotlin Gradle Plugin 2.0+, proyek ini memakai 1.9.22) sehingga
// Build APK run #105 gagal. Hanya satu izin yang dibutuhkan, jadi channel
// native lebih andal daripada membawa plugin sebesar itu.
class MainActivity : FlutterFragmentActivity() {
    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(statusString())
                "request" -> requestNotificationPermission(result)
                "openSettings" -> {
                    openNotificationSettings()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        // v1.3.6: channel update aplikasi — unduh APK di dalam aplikasi
        // (sisi Dart, paket http), lalu verifikasi sidik jari + jalankan
        // installer sistem di sini. Sengaja MethodChannel kecil, BUKAN
        // plugin Flutter baru (pelajaran permission_handler /
        // flutter_timezone: plugin baru berisiko merusak Build APK).
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            UPDATE_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "canInstallUnknownApps" -> result.success(canInstallUnknownApps())
                "openInstallSettings" -> {
                    openInstallSettings()
                    result.success(null)
                }
                "verifyAndInstall" -> {
                    val path = call.argument<String>("path")
                    val expected = call.argument<String>("expectedFingerprint")
                    if (path == null || expected == null) {
                        result.error("BAD_ARGS", "path / expectedFingerprint wajib", null)
                    } else {
                        result.success(verifyAndInstall(path, expected))
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_NOTIFICATIONS) {
            val result = pendingResult
            pendingResult = null
            // Jawab dengan status sesudahnya (granted / denied /
            // deniedNeverAskAgain); sisi Dart yang memetakan
            // deniedNeverAskAgain ke denied vs permanen.
            result?.success(statusString())
        }
    }

    private fun statusString(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return "granted"
        }
        if (ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
        ) {
            return "granted"
        }
        return if (ActivityCompat.shouldShowRequestPermissionRationale(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            )
        ) {
            "denied"
        } else {
            "deniedNeverAskAgain"
        }
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success("granted")
            return
        }
        if (ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
        ) {
            result.success("granted")
            return
        }
        // Bila ada permintaan yang masih berjalan, jawab dengan status
        // saat ini daripada menumpuk permintaan dialog sistem.
        if (pendingResult != null) {
            result.success(statusString())
            return
        }
        pendingResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQUEST_NOTIFICATIONS,
        )
    }

    private fun openNotificationSettings() {
        try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            } else {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", packageName, null)
                }
            }
            startActivity(intent)
        } catch (_: Exception) {
            // Abaikan — pengguna tetap bisa membuka Pengaturan HP manual.
        }
    }

    // ================= UPDATE APLIKASI (v1.3.6) =================

    /// Apakah aplikasi boleh meng-install APK dari sumber tidak dikenal
    /// (izin REQUEST_INSTALL_PACKAGES, Android 8+). Di bawah Android 8
    /// izin ini tidak ada — instalasi dari APK selalu diizinkan.
    private fun canInstallUnknownApps(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    /// Buka layar pengaturan sistem "Install aplikasi tidak dikenal"
    /// untuk aplikasi ini (sekali saja, pertama kali update).
    private fun openInstallSettings() {
        try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                    data = Uri.parse("package:$packageName")
                }
            } else {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", packageName, null)
                }
            }
            startActivity(intent)
        } catch (_: Exception) {
            // Abaikan — pengguna tetap bisa membuka Pengaturan HP manual.
        }
    }

    /// Verifikasi sidik jari sertifikat APK di [path] lalu jalankan
    /// installer sistem bila cocok. Mengembalikan:
    /// - "ok" → installer dibuka.
    /// - "mismatch:<sidik jari asli>" → sidik jari TIDAK COCOK, instalasi
    ///   DIBATALKAN (APK bukan dari keystore tetap proyek).
    /// - "error:<pesan>" → file bukan APK / tidak bisa dibaca / gagal
    ///   membuka installer.
    private fun verifyAndInstall(path: String, expectedFingerprint: String): String {
        return try {
            val file = File(path)
            if (!file.exists()) return "error:File APK tidak ditemukan"
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                packageManager.getPackageArchiveInfo(
                    path,
                    PackageManager.GET_SIGNING_CERTIFICATES,
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageArchiveInfo(
                    path,
                    PackageManager.GET_SIGNATURES,
                )
            } ?: return "error:File bukan APK yang valid"
            val certs: Array<out Signature>? =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    info.signingInfo?.apkContentsSigners
                } else {
                    @Suppress("DEPRECATION")
                    info.signatures
                }
            val cert = certs?.firstOrNull()
                ?: return "error:Tidak ada sertifikat pada APK"
            val digest = MessageDigest.getInstance("SHA-256")
                .digest(cert.toByteArray())
            val actual = digest.joinToString(":") { "%02X".format(it) }
            val norm = { s: String -> s.uppercase().replace(":", "").replace(" ", "") }
            if (norm(actual) != norm(expectedFingerprint)) return "mismatch:$actual"
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                file,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(intent)
            "ok"
        } catch (e: Exception) {
            "error:${e.message ?: "gagal membuka installer"}"
        }
    }

    companion object {
        private const val CHANNEL = "yafi/notification_permission"
        private const val UPDATE_CHANNEL = "yafi/app_update"
        private const val REQUEST_NOTIFICATIONS = 9001
    }
}
