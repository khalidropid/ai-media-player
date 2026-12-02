package com.khalidropid.ai_media_player

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.khalidropid.ai_media_player/share_method"
    private val eventChannelName = "com.khalidropid.ai_media_player/share_events"

    private var eventSink: EventChannel.EventSink? = null
    private var pendingShare: Map<String, Any?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingShare = readShareIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "getInitialShare") {
                    val value = pendingShare
                    pendingShare = null
                    result.success(value)
                } else {
                    result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    pendingShare?.let {
                        eventSink?.success(it)
                        pendingShare = null
                    }
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val shared = readShareIntent(intent) ?: return
        val sink = eventSink
        if (sink != null) {
            sink.success(shared)
        } else {
            pendingShare = shared
        }
    }

    private fun readShareIntent(intent: Intent?): Map<String, Any?>? {
        if (intent == null) return null
        val mimeType = intent.type ?: ""
        return when (intent.action) {
            Intent.ACTION_SEND -> {
                val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
                val uri = if (android.os.Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
                mapOf(
                    "text" to text,
                    "path" to uri?.let(::copySharedUri),
                    "mimeType" to mimeType
                )
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                @Suppress("DEPRECATION")
                val uris = intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
                mapOf(
                    "text" to intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString(),
                    "path" to uris?.firstOrNull()?.let(::copySharedUri),
                    "mimeType" to mimeType
                )
            }
            Intent.ACTION_VIEW -> {
                val uri = intent.data ?: return null
                mapOf(
                    "text" to if (uri.scheme == "http" || uri.scheme == "https") uri.toString() else null,
                    "path" to if (uri.scheme == "content") copySharedUri(uri) else null,
                    "mimeType" to mimeType
                )
            }
            else -> null
        }
    }

    private fun copySharedUri(uri: Uri): String? {
        return try {
            val displayName = contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    cursor.getString(cursor.getColumnIndexOrThrow(OpenableColumns.DISPLAY_NAME))
                } else null
            } ?: "shared_media"

            val safeName = displayName.replace(Regex("[^A-Za-z0-9._-]"), "_")
            val target = File(cacheDir, "incoming_${System.currentTimeMillis()}_$safeName")
            contentResolver.openInputStream(uri)?.use { input ->
                target.outputStream().use { output -> input.copyTo(output) }
            } ?: return null
            target.absolutePath
        } catch (_: Exception) {
            null
        }
    }
}
