package dev.swar.hello_res

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.FileNotFoundException

/** Private, read-only artwork source for audio_service's metadata worker.
 * Android receives the decoded bitmap. No external storage grant is needed.
 */
class CoverProvider : ContentProvider() {
    override fun onCreate() = true

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw FileNotFoundException()
        val app = requireNotNull(context)
        val parts = uri.pathSegments
        val file = try {
            when {
                parts.size == 3 && parts[0] == "phone" ->
                    PhoneCatalog(app).artwork(parts[2], parts[1])?.let { File(it) }
                parts.size == 2 && parts[0] == "demo" &&
                    parts[1] in setOf("dusk", "tide", "orbit") -> {
                    val name = parts[1] + ".png"
                    val target = File(app.cacheDir, "session-$name")
                    if (target.length() == 0L) {
                        val tmp = File.createTempFile("session", ".tmp", app.cacheDir)
                        try {
                            app.assets.open("flutter_assets/assets/covers/$name").use { input ->
                                tmp.outputStream().use { input.copyTo(it) }
                            }
                            tmp.renameTo(target)
                        } finally {
                            tmp.delete()
                        }
                    }
                    target
                }
                else -> null
            }
        } catch (_: Exception) {
            // A removed song or revoked grant must not block playback metadata.
            null
        } ?: throw FileNotFoundException()
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun getType(uri: Uri) =
        if (uri.pathSegments.firstOrNull() == "demo") "image/png" else "image/jpeg"

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?,
                       selectionArgs: Array<out String>?, sortOrder: String?): Cursor? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?,
                        selectionArgs: Array<out String>?) = 0
}
