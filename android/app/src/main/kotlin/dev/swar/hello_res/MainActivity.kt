package dev.swar.hello_res

import android.content.ClipData
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File
import android.os.Build
import android.os.Bundle
import android.view.HapticFeedbackConstants as Feedback
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Flutter draws the same icon in its first frame. Avoid fading a
        // second copy over the record as it starts moving.
        if (Build.VERSION.SDK_INT >= 31) {
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
    }

    private var waveform: WaveformChannel? = null
    private var deviceMusic: DeviceMusicChannel? = null
    private var updates: MethodChannel? = null
    private var recap: MethodChannel? = null
    private var haptics: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        updates = updateChannel(flutterEngine.dartExecutor.binaryMessenger)
        recap = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.swar.hello_res/recap").also {
            it.setMethodCallHandler { call, result ->
                if (call.method != "share") return@setMethodCallHandler result.notImplemented()
                try {
                    val file = File(cacheDir, "recaps/${call.arguments as Long}.png")
                    require(file.isFile)
                    val uri = FileProvider.getUriForFile(this, "$packageName.recaps", file)
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = "image/png"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        clipData = ClipData.newUri(contentResolver, "Hello Res Recap", uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(Intent.createChooser(send, "Share recap"))
                    result.success(null)
                } catch (e: Exception) {
                    result.error("share", "Unable to open sharing", null)
                }
            }
        }
        waveform = WaveformChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        deviceMusic = DeviceMusicChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        haptics = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.swar.hello_res/haptics").also {
            it.setMethodCallHandler { call, result ->
                val modern = Build.VERSION.SDK_INT >= 34
                val effect = when (call.method) {
                    "select" -> if (modern) Feedback.SEGMENT_TICK else Feedback.CLOCK_TICK
                    "scrub" -> if (modern) Feedback.SEGMENT_FREQUENT_TICK else Feedback.CLOCK_TICK
                    "enable" -> if (modern) Feedback.TOGGLE_ON else Feedback.CONTEXT_CLICK
                    "disable" -> if (modern) Feedback.TOGGLE_OFF else Feedback.CLOCK_TICK
                    "confirm" -> if (Build.VERSION.SDK_INT >= 30) Feedback.CONFIRM else Feedback.CONTEXT_CLICK
                    "press" -> Feedback.VIRTUAL_KEY
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                // Android selects the device-specific effect and applies touch preferences.
                val view = window.decorView
                result.success(view.hasWindowFocus() && view.performHapticFeedback(effect))
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        deviceMusic?.permissionResult(requestCode)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        updates?.setMethodCallHandler(null)
        updates = null
        recap?.setMethodCallHandler(null)
        recap = null
        haptics?.setMethodCallHandler(null)
        haptics = null
        waveform?.close()
        waveform = null
        deviceMusic?.close()
        deviceMusic = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
