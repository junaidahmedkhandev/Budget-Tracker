package kitaab.app

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * The app's only activity.
 *
 * An email link opens it with the link as the intent's data, and Flutter's deep linking hands the link to
 * the router once (2C plan §2.1). The token in the link's fragment is a secret, so the link mustn't come back:
 * - Flutter reads the data in onCreate and onStart; after that, the data is dropped from the intent.
 * - A launch from Recents, or a recreated activity, brings back the old intent: its data is dropped before
 *   Flutter can read it.
 *
 * The "kitaab/platform" channel (lib/core/platform) empties the clipboard after a pasted link is used.
 */
class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState != null || fromHistory) {
            dropLinkData()
        }
        super.onCreate(savedInstanceState)
    }

    override fun onStart() {
        // The first onStart sends the initial route to Flutter; the data isn't needed after that.
        super.onStart()
        dropLinkData()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kitaab/platform").setMethodCallHandler { call, result ->
            when (call.method) {
                "clearClipboard" -> {
                    clearClipboard()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun dropLinkData() {
        if (intent?.data != null) {
            intent = Intent(intent).setData(null)
        }
    }

    private fun clearClipboard() {
        val clipboard = getSystemService(ClipboardManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            clipboard.clearPrimaryClip()
        } else {
            // clearPrimaryClip() needs API 28; below that, an empty clip replaces the link.
            clipboard.setPrimaryClip(ClipData.newPlainText("", ""))
        }
    }
}
