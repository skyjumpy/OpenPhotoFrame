package io.github.micw.openphotoframe

import android.os.StatFs
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Tells how much storage is left, which Dart can't find out by itself. */
class StorageHandler {
    companion object {
        private const val CHANNEL = "io.github.micw.openphotoframe/storage"
    }

    fun configureChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            val path = call.argument<String>("path")
            when {
                call.method != "getFreeSpace" -> result.notImplemented()
                path == null -> result.error("INVALID_ARGUMENT", "path is required", null)
                else -> try {
                    result.success(StatFs(path).availableBytes)
                } catch (e: IllegalArgumentException) {
                    result.error("UNKNOWN_PATH", e.message, null)
                }
            }
        }
    }
}
