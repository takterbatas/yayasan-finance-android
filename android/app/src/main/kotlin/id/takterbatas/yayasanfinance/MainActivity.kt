package id.takterbatas.yayasanfinance

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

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

    companion object {
        private const val CHANNEL = "yafi/notification_permission"
        private const val REQUEST_NOTIFICATIONS = 9001
    }
}
