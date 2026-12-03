package com.syncnotes.sync_notes

import android.content.ClipboardManager
import android.content.Context
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mikagami/window")
            .setMethodCallHandler { call, result ->
                if (call.method == "getClipboardImage") {
                    result.success(readClipboardImage())
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun readClipboardImage(): Map<String, Any>? {
        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
            ?: return null
        val clip = clipboard.primaryClip ?: return null
        if (clip.itemCount == 0) return null

        for (i in 0 until clip.itemCount) {
            val uri = clip.getItemAt(i).uri ?: continue
            val mimeType = contentResolver.getType(uri) ?: continue
            if (!mimeType.startsWith("image/")) continue

            try {
                val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                if (bytes != null && bytes.isNotEmpty()) {
                    val ext = MimeTypeMap.getSingleton()
                        .getExtensionFromMimeType(mimeType)
                        ?.lowercase()
                        ?: "png"
                    return mapOf(
                        "bytes" to bytes,
                        "extension" to ext,
                    )
                }
            } catch (_: Exception) {
                // Игнорируем недоступные URI буфера обмена
            }
        }
        return null
    }
}
