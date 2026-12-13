package dev.swar.hello_res

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.CancellationException
import java.util.concurrent.Executors

/** Decodes local media independently of playback. No microphone or audio session access. */
class WaveformChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "dev.swar.hello_res/waveform")
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    @Volatile private var active: Int? = null
    @Volatile private var closed = false

    init {
        channel.setMethodCallHandler { call, result ->
            val id = call.argument<Int>("request")
            val path = call.argument<String>("path")
            when (call.method) {
                "cancel" -> {
                    if (active == id) active = null
                    result.success(null)
                }
                "analyze" -> {
                    if (path == null || id == null) {
                        result.error("input", "Missing local audio path or request number", null)
                        return@setMethodCallHandler
                    }
                    val asset = call.argument<Boolean>("asset") == true
                    active = id
                    worker.execute {
                        Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
                        try {
                            val values = decode(path, asset, id)
                            main.post { if (!closed) result.success(if (active == id) values else null) }
                        } catch (_: CancellationException) {
                            main.post { if (!closed) result.success(null) }
                        } catch (error: Exception) {
                            main.post { if (!closed) result.error("decode", error.message, null) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun close() {
        closed = true
        active = null
        channel.setMethodCallHandler(null)
        worker.shutdownNow()
    }

    private fun checkActive(id: Int) {
        if (closed || active != id) throw CancellationException()
    }

    private fun decode(path: String, asset: Boolean, id: Int): DoubleArray {
        checkActive(id)
        val source = MediaExtractor()
        try {
            if (asset) {
                context.assets.openFd("flutter_assets/$path").use {
                    source.setDataSource(it.fileDescriptor, it.startOffset, it.length)
                }
            } else if (path.startsWith("content://")) {
                source.setDataSource(context, Uri.parse(path), null)
            } else {
                source.setDataSource(path)
            }
            val index = (0 until source.trackCount).first {
                source.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            }
            source.selectTrack(index)
            val format = source.getTrackFormat(index)
            val mime = requireNotNull(format.getString(MediaFormat.KEY_MIME))
            val bins = Energy()
            if (mime == "audio/raw") {
                bins.configure(format)
                val pcm = ByteBuffer.allocateDirect(1024 * 1024).order(ByteOrder.nativeOrder())
                while (true) {
                    checkActive(id)
                    pcm.clear()
                    val size = source.readSampleData(pcm, 0)
                    if (size < 0) break
                    pcm.position(0)
                    pcm.limit(size)
                    bins.append(pcm)
                    if (!source.advance()) break
                }
            } else {
                val decoder = MediaCodec.createDecoderByType(mime)
                try {
                    decoder.configure(format, null, null, 0)
                    decoder.start()
                    drain(source, decoder, bins, id)
                } finally {
                    decoder.release()
                }
            }
            return bins.finish()
        } finally {
            source.release()
        }
    }

    private fun drain(source: MediaExtractor, codec: MediaCodec, bins: Energy, id: Int) {
        val info = MediaCodec.BufferInfo()
        var sentEnd = false
        var lastWork = SystemClock.elapsedRealtime()
        while (true) {
            checkActive(id)
            var worked = false
            if (!sentEnd) {
                val index = codec.dequeueInputBuffer(0)
                if (index >= 0) {
                    val buffer = requireNotNull(codec.getInputBuffer(index))
                    val size = source.readSampleData(buffer, 0)
                    if (size < 0) {
                        codec.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        sentEnd = true
                    } else {
                        codec.queueInputBuffer(index, 0, size, source.sampleTime, 0)
                        source.advance()
                    }
                    worked = true
                }
            }
            val index = codec.dequeueOutputBuffer(info, if (worked) 0L else 5000L)
            if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                bins.configure(codec.outputFormat)
                worked = true
            } else if (index >= 0) {
                try {
                    if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                        if (!bins.configured) bins.configure(codec.outputFormat)
                        val buffer = requireNotNull(codec.getOutputBuffer(index))
                        buffer.position(info.offset)
                        buffer.limit(info.offset + info.size)
                        bins.append(buffer.order(ByteOrder.nativeOrder()))
                    }
                } finally {
                    codec.releaseOutputBuffer(index, false)
                }
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                worked = true
            }
            val now = SystemClock.elapsedRealtime()
            if (worked) lastWork = now
            check(now - lastWork < 10_000) { "Audio decoder stalled" }
        }
    }
}

/** Keep only the mean squared sample amplitude in each 10 ms interval.
 * Squaring before combining channels preserves out-of-phase stereo. */
private class Energy {
    private var encoding = AudioFormat.ENCODING_PCM_16BIT
    private var window = 0
    private var samples = 0
    private var sum = 0.0
    private var count = 0
    private var data = DoubleArray(8192)
    val configured get() = window > 0

    fun configure(format: MediaFormat) {
        val channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        val rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        require(rate > 0 && channels > 0)
        window = maxOf(1, (rate + 50) / 100) * channels
        encoding = if (format.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
            format.getInteger(MediaFormat.KEY_PCM_ENCODING)
        } else AudioFormat.ENCODING_PCM_16BIT
    }

    fun append(buffer: ByteBuffer) {
        while (buffer.hasRemaining()) {
            val sample = when (encoding) {
                AudioFormat.ENCODING_PCM_16BIT -> buffer.short / 32768.0
                AudioFormat.ENCODING_PCM_FLOAT -> buffer.float.toDouble()
                AudioFormat.ENCODING_PCM_8BIT -> ((buffer.get().toInt() and 255) - 128) / 128.0
                AudioFormat.ENCODING_PCM_24BIT_PACKED -> {
                    val lo = buffer.get().toInt() and 255
                    val mid = buffer.get().toInt() and 255
                    val hi = buffer.get().toInt()
                    (lo or (mid shl 8) or (hi shl 16)) / 8388608.0
                }
                AudioFormat.ENCODING_PCM_32BIT -> buffer.int / 2147483648.0
                else -> error("Unsupported PCM encoding")
            }
            sum += sample * sample
            if (++samples >= window) flush()
        }
    }

    private fun flush() {
        if (count == data.size) data = data.copyOf(data.size * 2)
        data[count++] = sum / samples
        samples = 0
        sum = 0.0
    }

    fun finish(): DoubleArray {
        if (samples > 0) flush()
        check(count > 0) { "Empty audio stream" }
        return data.copyOf(count)
    }
}
