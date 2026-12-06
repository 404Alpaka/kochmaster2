package com.example.kochmaster

import io.flutter.embedding.android.FlutterActivity
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var authChannel: MethodChannel? = null
    private var pendingAuthLink: String? = null
    private fun authLink(value: String?): String? {
        if (value == null) return null
        val uri = Uri.parse(value)
        return if (uri.scheme == "mise" && uri.host == "auth-callback" && (uri.path.isNullOrEmpty() || uri.path == "/")) value else null
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingAuthLink = authLink(intent?.dataString)
        authChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mise/auth_links")
        authChannel!!.setMethodCallHandler { call, result ->
            if (call.method == "getInitialLink") {
                val value = pendingAuthLink
                pendingAuthLink = null
                result.success(value)
            } else result.notImplemented()
        }
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = authLink(intent.dataString) ?: return
        pendingAuthLink = link
        authChannel?.invokeMethod("authLink", link)
    }
}
