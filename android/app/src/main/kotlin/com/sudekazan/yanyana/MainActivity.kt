package com.sudekazan.yanyana

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Google sign-in on Android needs the web OAuth client id that the
        // google-services plugin generates from google-services.json.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yanyana/google_config")
            .setMethodCallHandler { call, result ->
                if (call.method == "hasWebClientId") {
                    val id = resources.getIdentifier("default_web_client_id", "string", packageName)
                    result.success(id != 0 && getString(id).isNotEmpty())
                } else {
                    result.notImplemented()
                }
            }
        // Opens this app's notification settings (the system prompt is
        // not shown again once the user declined it).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yanyana/settings")
            .setMethodCallHandler { call, result ->
                if (call.method == "openNotificationSettings") {
                    val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    } else {
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            .setData(Uri.parse("package:$packageName"))
                    }
                    startActivity(intent)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }
}
