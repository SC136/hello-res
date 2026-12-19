package dev.swar.hello_res

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

@Suppress("DEPRECATION")
fun Activity.updateChannel(messenger: BinaryMessenger) =
    MethodChannel(messenger, "dev.swar.hello_res/updates").also { channel ->
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "version" -> result.success(packageManager.getPackageInfo(packageName, 0).versionName)
                    "install" -> {
                        val file = File(cacheDir, "updates/update.apk")
                        val expected = call.arguments as String
                        Thread {
                            val valid = runCatching {
                                val flags = PackageManager.GET_SIGNATURES
                                val current = packageManager.getPackageInfo(packageName, flags)
                                val apk = packageManager.getPackageArchiveInfo(file.path, flags)
                                apk != null && apk.packageName == packageName &&
                                    apk.versionName == expected && apk.versionCode > current.versionCode &&
                                    !current.signatures.isNullOrEmpty() &&
                                    current.signatures.contentEquals(apk.signatures)
                            }.getOrDefault(false)
                            runOnUiThread {
                                try {
                                    if (!valid) {
                                        file.delete()
                                        result.error("invalid", "Incompatible update", null)
                                    } else if (!hasWindowFocus() || isFinishing || isDestroyed) {
                                        result.error("inactive", "Return to Hello Res", null)
                                    } else if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                                        startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                                        result.success(false)
                                    } else {
                                        val uri = FileProvider.getUriForFile(this, "$packageName.recaps", file)
                                        startActivity(Intent(Intent.ACTION_VIEW).apply {
                                            setDataAndType(uri, "application/vnd.android.package-archive")
                                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                        })
                                        result.success(true)
                                    }
                                } catch (e: Exception) {
                                    result.error("install", "Installer unavailable", null)
                                }
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("updates", "Unable to access package", null)
            }
        }
    }
