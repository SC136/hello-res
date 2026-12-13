package dev.swar.hello_res

import android.content.Context
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.net.Uri
import java.io.File

/** Reads headers on the catalog worker. These are source properties, not DAC settings. */
fun audioDetails(context: Context, source: String, asset: Boolean): Map<String, Any> {
    val info = mutableMapOf<String, Any>()
    val uri = Uri.parse(source)
    val reader = MediaMetadataRetriever()
    val extractor = MediaExtractor()
    try {
        fun tags() {
            fun read(key: Int) = reader.extractMetadata(key)?.toLongOrNull()?.takeIf { it > 0 }
            read(MediaMetadataRetriever.METADATA_KEY_BITRATE)?.let { info["bps"] = it }
            read(MediaMetadataRetriever.METADATA_KEY_DURATION)?.let { info["ms"] = it }
            if (android.os.Build.VERSION.SDK_INT >= 31) {
                read(MediaMetadataRetriever.METADATA_KEY_BITS_PER_SAMPLE)?.let { info["bits"] = it }
                read(MediaMetadataRetriever.METADATA_KEY_SAMPLERATE)?.let { info["hz"] = it }
            }
        }
        when {
            asset -> context.assets.openFd("flutter_assets/$source").use {
                info["bytes"] = it.length
                runCatching { reader.setDataSource(it.fileDescriptor, it.startOffset, it.length); tags() }
                extractor.setDataSource(it.fileDescriptor, it.startOffset, it.length)
            }
            uri.scheme == "content" -> {
                context.contentResolver.openAssetFileDescriptor(uri, "r")?.use {
                    if (it.length > 0) info["bytes"] = it.length
                }
                runCatching { reader.setDataSource(context, uri); tags() }
                extractor.setDataSource(context, uri, null)
            }
            else -> {
                info["bytes"] = File(source).length()
                runCatching { reader.setDataSource(source); tags() }
                extractor.setDataSource(source)
            }
        }
        for (i in 0 until extractor.trackCount) {
            val format = extractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
            if (!mime.startsWith("audio/")) continue
            info["mime"] = mime
            for ((key, field) in listOf(
                MediaFormat.KEY_SAMPLE_RATE to "hz",
                MediaFormat.KEY_CHANNEL_COUNT to "channels",
                MediaFormat.KEY_BIT_RATE to "bps",
                "bits-per-sample" to "bits"
            )) {
                if (format.containsKey(key)) {
                    format.getInteger(key).takeIf { it > 0 }?.let { info[field] = it }
                }
            }
            break
        }
    } catch (_: Exception) {
        // Unsupported containers may still have useful tags.
    } finally {
        extractor.release()
        reader.release()
    }
    return info
}
