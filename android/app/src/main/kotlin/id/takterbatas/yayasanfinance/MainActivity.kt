package id.takterbatas.yayasanfinance

import io.flutter.embedding.android.FlutterFragmentActivity

// v1.2.3: HARUS FlutterFragmentActivity, BUKAN FlutterActivity.
// local_auth_android membutuhkan FragmentActivity untuk menampilkan
// BiometricPrompt; dengan FlutterActivity, authenticate() selalu melempar
// PlatformException 'no_fragment_activity' dan sidik jari tidak pernah
// bisa diaktifkan — itu akar kegagalan sejak v1.0.0.
class MainActivity : FlutterFragmentActivity()
