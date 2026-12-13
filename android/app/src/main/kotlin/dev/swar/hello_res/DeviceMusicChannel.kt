package dev.swar.hello_res

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.Context
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.DataInputStream
import java.io.File
import java.util.concurrent.Executors

class DeviceMusicChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "dev.swar.hello_res/phone")
    private val catalog = PhoneCatalog(activity.applicationContext)
    private val main = Handler(Looper.getMainLooper())
    private val queries = Executors.newSingleThreadExecutor()
    private val covers = Executors.newSingleThreadExecutor()
    private val prefs = activity.getSharedPreferences("music-access", Activity.MODE_PRIVATE)
    private val requestCode = 6108
    private var pending: MethodChannel.Result? = null
    private var watching = false
    private var closed = false
    private val permission = if (Build.VERSION.SDK_INT >= 33) {
        Manifest.permission.READ_MEDIA_AUDIO
    } else Manifest.permission.READ_EXTERNAL_STORAGE

    private val refresh = Runnable { if (!closed) channel.invokeMethod("changed", null) }
    private val observer = object : ContentObserver(main) {
        override fun onChange(selfChange: Boolean) {
            main.removeCallbacks(refresh)
            main.postDelayed(refresh, 950)
        }
    }

    private fun granted() = activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    // Only resolve the requested audio row. Android can grant access to the audio
    // while hiding adjacent documents, so neither lookup depends on the other.
    @Suppress("DEPRECATION")
    private fun lyrics(source: String): Map<String, String?>? {
        val uri = Uri.parse(source)
        val parts = uri.pathSegments
        if (uri.scheme != "content" || uri.authority != MediaStore.AUTHORITY ||
            parts.size != 4 || parts[1] != "audio" || parts[2] != "media" ||
            parts[3].toLongOrNull() == null
        ) return null
        val path = activity.contentResolver.query(
            uri, arrayOf(MediaStore.Audio.Media.DATA), null, null, null
        )?.use { if (it.moveToFirst()) it.getString(0) else null } ?: return null
        val audio = File(path)
        if (!audio.isAbsolute) return null
        val sidecar = sequenceOf("lrc", "LRC").mapNotNull { extension ->
            try {
                val file = File(audio.parentFile, "${audio.nameWithoutExtension}.$extension")
                val size = file.length()
                if (size !in 1L..524288L || !file.isFile) return@mapNotNull null
                val bytes = ByteArray(size.toInt())
                DataInputStream(file.inputStream()).use { it.readFully(bytes) }
                val bom = if (bytes.size < 2) 0 else
                    ((bytes[0].toInt() and 255) shl 8) or (bytes[1].toInt() and 255)
                val encoding = if (bom == 0xFEFF || bom == 0xFFFE) Charsets.UTF_16 else Charsets.UTF_8
                String(bytes, encoding).removePrefix("\uFEFF").takeIf { it.isNotBlank() }
            } catch (_: Exception) { null }
        }.firstOrNull()
        // Dart's existing tag reader needs a seekable File. Verify an actual
        // open because MediaStore can expose a path that scoped storage denies.
        val readable = try {
            audio.inputStream().use { path }
        } catch (_: Exception) { null }
        if (readable == null && sidecar == null) return null
        return mapOf("text" to sidecar, "path" to readable)
    }

    private fun status(): String {
        val allowed = granted()
        if (allowed && !watching) {
            activity.contentResolver.registerContentObserver(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, true, observer
            )
            watching = true
        } else if (!allowed && watching) {
            activity.contentResolver.unregisterContentObserver(observer)
            watching = false
        }
        return when {
            allowed -> "granted"
            !prefs.getBoolean(permission, false) -> "new"
            activity.shouldShowRequestPermissionRationale(permission) -> "denied"
            else -> "settings"
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pinWidget" -> {
                    val manager = android.appwidget.AppWidgetManager.getInstance(activity)
                    result.success(Build.VERSION.SDK_INT >= 26 && manager.isRequestPinAppWidgetSupported &&
                        manager.requestPinAppWidget(android.content.ComponentName(activity, MusicWidget::class.java), null, null))
                }
                "widget" -> {
                    val app = activity.applicationContext
                    app.getSharedPreferences("widget", Context.MODE_PRIVATE).edit()
                        .putString("title",call.argument<String>("title"))
                        .putString("artist",call.argument<String>("artist"))
                        .putString("cover",call.argument<String>("cover"))
                        .putBoolean("playing",call.argument<Boolean>("playing") == true).apply()
                    covers.execute { runCatching { MusicWidget.update(app) } }
                    result.success(null)
                }
                "status" -> result.success(status())
                "request" -> {
                    when {
                        granted() -> result.success(status())
                        pending != null -> result.error("busy", "Already requesting access", null)
                        status() == "settings" -> {
                            activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:" + activity.packageName)))
                            result.success("settings")
                        }
                        else -> {
                            pending = result
                            activity.requestPermissions(arrayOf(permission), requestCode)
                        }
                    }
                }
                "scan" -> {
                    val imported = call.argument<Map<String, String>>("imported").orEmpty()
                    queries.execute {
                        try {
                            if (!granted()) throw SecurityException()
                            val sizes = imported.entries.groupBy({ File(it.value).length() }, { it.key })
                            val rows = catalog.songs(sizes)
                            main.post {
                                if (!closed) {
                                    if (granted()) {
                                        Log.i("HelloResLibrary", "Found ${rows.size} music tracks")
                                        result.success(rows)
                                    } else result.error("permission", "Music access changed", null)
                                }
                            }
                        } catch (_: Exception) {
                            main.post {
                                if (!closed) result.error(if (granted()) "scan" else "permission",
                                    "Could not read the music library", null)
                            }
                        }
                    }
                }
                "audioDetails" -> {
                    val source = call.argument<String>("source").orEmpty()
                    val asset = call.argument<Boolean>("asset") == true
                    queries.execute {
                        val info = try {
                            audioDetails(activity.applicationContext, source, asset)
                        } catch (_: Exception) { null }
                        main.post { if (!closed) result.success(info) }
                    }
                }
                "lyrics" -> {
                    val source = call.argument<String>("source").orEmpty()
                    queries.execute {
                        val local = try {
                            if (granted()) lyrics(source) else null
                        } catch (_: Exception) { null }
                        main.post { if (!closed) result.success(if (granted()) local else null) }
                    }
                }
                "artwork" -> {
                    val uri = requireNotNull(call.argument<String>("source"))
                    val key = requireNotNull(call.argument<String>("key"))
                    covers.execute {
                        val path = try {
                            if (granted()) catalog.artwork(uri, key) else null
                        } catch (_: Exception) { null }
                        main.post { if (!closed) result.success(path) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun permissionResult(code: Int) {
        if (code != requestCode) return
        prefs.edit().putBoolean(permission, true).apply()
        pending?.success(status())
        pending = null
    }

    fun close() {
        closed = true
        pending?.success("denied")
        pending = null
        if (watching) activity.contentResolver.unregisterContentObserver(observer)
        main.removeCallbacks(refresh)
        channel.setMethodCallHandler(null)
        queries.shutdownNow()
        covers.shutdownNow()
    }
}
