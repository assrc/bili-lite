package app.bililite.bili_lite

import android.os.Build
import android.webkit.CookieManager
import android.webkit.WebView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.bililite/cookies"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getCookies" -> {
                    try {
                        val url = call.argument<String>("url") ?: ""
                        val cookies = getCookiesForUrl(url)
                        result.success(cookies)
                    } catch (e: Exception) {
                        result.error("COOKIE_ERROR", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun getCookiesForUrl(url: String): Map<String, String> {
        val cookieManager = CookieManager.getInstance()
        val rawCookie = cookieManager.getCookie(url) ?: return emptyMap()

        // Parse cookie string into map.
        val cookies = mutableMapOf<String, String>()
        for (part in rawCookie.split(";")) {
            val trimmed = part.trim()
            val eqIndex = trimmed.indexOf('=')
            if (eqIndex > 0) {
                val name = trimmed.substring(0, eqIndex).trim()
                val value = trimmed.substring(eqIndex + 1).trim()
                cookies[name] = value
            }
        }
        return cookies
    }
}
