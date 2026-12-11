package com.sam.warehouse_inventory_app

import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sam/app_info")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "signingSha1" -> result.success(signingSha1())
                    else -> result.notImplemented()
                }
            }
    }

    /// بصمة SHA-1 لمفتاح توقيع هذه النسخة، لعرضها في شاشة إعداد Google.
    private fun signingSha1(): String {
        return try {
            val pm = packageManager
            val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                pm.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                    .signingInfo?.apkContentsSigners
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
                    .signatures
            } ?: return ""
            val md = MessageDigest.getInstance("SHA-1")
            signatures.forEach { md.update(it.toByteArray()) }
            md.digest().joinToString(":") { "%02X".format(it) }
        } catch (e: Exception) {
            ""
        }
    }
}
