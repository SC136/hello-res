package dev.swar.hello_res

import android.content.ContentUris
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.MediaStore.Audio.Media as Audio
import android.util.Size
import java.io.File
import java.security.MessageDigest
import java.util.Locale

/** Blocking MediaStore operations. Call on the catalog worker. */
class PhoneCatalog(private val context: Context) {
    private val resolver = context.contentResolver
    private val excludedFolders = setOf(
        "alarms", "notifications", "ringtones", "podcasts", "audiobooks", "recordings",
        "call recordings", "callrecordings", "callrecord", "recorder", "voicerecorder",
        "voice recordings", "voice recorder", "sound_recorder", "sound recordings",
        "whatsapp voice notes", "whatsapp business voice notes", "telegram voice",
        "telegram voice notes", "voice notes", "voice messages", "voicenotes", "voice2",
    )

    @Suppress("DEPRECATION") // DATA only supplies the parent directory before API 29.
    fun songs(imported: Map<Long, List<String>>): List<Map<String, Any?>> {
        val sdk = Build.VERSION.SDK_INT
        val folder = if (sdk >= 29) Audio.RELATIVE_PATH else Audio.DATA
        val fields = mutableListOf(
            Audio._ID, Audio.DISPLAY_NAME, Audio.TITLE, Audio.ARTIST, Audio.ALBUM,
            Audio.ALBUM_ID, Audio.SIZE, Audio.DATE_MODIFIED, folder,
        )
        val exclude = mutableListOf(
            Audio.IS_RINGTONE, Audio.IS_ALARM, Audio.IS_NOTIFICATION, Audio.IS_PODCAST,
        )
        if (sdk >= 29) {
            fields.add(Audio.VOLUME_NAME)
            exclude.add(Audio.IS_AUDIOBOOK)
            exclude.add(Audio.IS_PENDING)
        }
        if (sdk >= 30) {
            fields.add(Audio.GENRE)
            fields.add(Audio.ALBUM_ARTIST)
            exclude.add(Audio.IS_TRASHED)
        }
        if (sdk >= 31) exclude.add(Audio.IS_RECORDING)
        // Use the music classification irrespective of the storage folder (including Downloads).
        val selection = "${Audio.IS_MUSIC} != 0 AND ${Audio.SIZE} > 0 AND " +
            exclude.joinToString(" AND ") { "($it IS NULL OR $it = 0)" }
        val order = "${Audio.DATE_ADDED} DESC, ${Audio.DATE_MODIFIED} DESC, ${Audio._ID} DESC"
        val rows = mutableListOf<MutableMap<String, Any?>>()
        val revisions = mutableMapOf<String, Long>()
        val cursor = checkNotNull(resolver.query(
            Audio.EXTERNAL_CONTENT_URI, fields.toTypedArray(), selection, null, order,
        )) { "MediaStore did not return an audio catalog." }
        cursor.use {
            val columns = fields.associateWith { name -> cursor.getColumnIndexOrThrow(name) }
            fun text(name: String) = columns[name]?.let(cursor::getString)
                ?.replace("\u0000", "")?.trim()?.takeUnless {
                    it.isEmpty() || it.equals(MediaStore.UNKNOWN_STRING, ignoreCase = true)
                }
            fun number(name: String) = cursor.getLong(columns.getValue(name))
            while (cursor.moveToNext()) {
                val stored = text(folder).orEmpty()
                val path = if (sdk >= 29) stored else stored.substringBeforeLast('/', "")
                if (path.lowercase(Locale.ROOT).split('/').any { it in excludedFolders }) continue
                val volume = if (sdk >= 29) text(Audio.VOLUME_NAME) ?: "external" else "external"
                val id = number(Audio._ID)
                val uri = ContentUris.withAppendedId(Audio.getContentUri(volume), id)
                val size = number(Audio.SIZE)
                val candidates = imported[size]
                if (!candidates.isNullOrEmpty() && importedId(uri)?.let(candidates::contains) == true) continue

                val file = text(Audio.DISPLAY_NAME).orEmpty()
                val stem = file.substringBeforeLast('.')
                val title = text(Audio.TITLE) ?: stem.substringAfter(" - ").ifBlank { "Track $id" }
                val artist = text(Audio.ARTIST) ?: (if (sdk >= 30) text(Audio.ALBUM_ARTIST) else null)
                    ?: stem.substringBefore(" - ", "").ifBlank { "Unknown artist" }
                val album = text(Audio.ALBUM) ?: "Unknown album"
                val albumId = number(Audio.ALBUM_ID)
                val key = if (albumId == 0L || album.equals("Unknown album", true) ||
                    album.equals("Unknown", true)
                ) "track-$volume-$id" else "album-$volume-$albumId"
                val modified = number(Audio.DATE_MODIFIED)
                revisions[key] = maxOf(revisions[key] ?: 0L, modified)
                rows.add(mutableMapOf(
                    "id" to "media-$volume-$id", "source" to uri.toString(),
                    "title" to title, "artist" to artist, "album" to album,
                    "genre" to if (sdk >= 30) text(Audio.GENRE).orEmpty() else "",
                    "format" to file.substringAfterLast('.', "").uppercase(Locale.ROOT),
                    "modified" to modified, "size" to size, "artKey" to key,
                ))
            }
        }
        // Share one cover across the album, invalidating it on a newer edit.
        for (row in rows) {
            val key = row["artKey"] as String
            row["artKey"] = "$key-${revisions.getValue(key)}"
        }
        return rows
    }

    private fun importedId(uri: Uri): String? = try {
        resolver.openInputStream(uri)?.use { input ->
            val digest = MessageDigest.getInstance("SHA-256")
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                digest.update(buffer, 0, count)
            }
            "local-${digest.digest().toHexString()}"
        }
    } catch (_: Exception) {
        null
    }

    fun artwork(source: String, artKey: String): String? {
        val uri = Uri.parse(source)
        if (uri.scheme != "content" || uri.authority != MediaStore.AUTHORITY) return null
        val name = MessageDigest.getInstance("SHA-256").digest(artKey.toByteArray()).toHexString()
        val dir = File(context.cacheDir, "phone-covers")
        val cover = File(dir, "$name.jpg")
        if (cover.length() > 0) return cover.path
        if (!dir.isDirectory && !dir.mkdirs() && !dir.isDirectory) return null
        val bitmap = embedded(uri) ?: if (Build.VERSION.SDK_INT >= 29) {
            try {
                resolver.loadThumbnail(uri, Size(1024, 1024), null)
            } catch (_: Exception) {
                null
            }
        } else null
        if (bitmap == null) return null
        var temp: File? = null
        return try {
            val file = File.createTempFile("art", ".tmp", dir)
            temp = file
            val ok = file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 91, it) }
            if (ok && file.renameTo(cover)) cover.path else null
        } catch (_: Exception) {
            null
        } finally {
            bitmap.recycle()
            temp?.delete()
        }
    }

    private fun embedded(uri: Uri): Bitmap? {
        val bytes = try {
            val reader = MediaMetadataRetriever()
            try {
                reader.setDataSource(context, uri)
                reader.embeddedPicture
            } finally {
                reader.release()
            }
        } catch (_: Exception) {
            null
        } ?: return null
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
        val edge = maxOf(options.outWidth, options.outHeight)
        if (edge <= 0) return null
        options.inJustDecodeBounds = false
        options.inSampleSize = 1
        while (edge / options.inSampleSize > 1536) options.inSampleSize *= 2
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
    }
}
