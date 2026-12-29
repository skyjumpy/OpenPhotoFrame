package io.github.skyjumpy.sendtoframe

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Answers the calls of `platform.dart`. [handleOther] gets those that only an
 * activity or the background job can answer.
 */
class PhoneChannel(
    private val context: Context,
    messenger: BinaryMessenger,
    private val handleOther: (MethodCall, MethodChannel.Result) -> Boolean,
) {
    private val channel = MethodChannel(messenger, "send_to_frame")

    // One at a time, because pictures need a lot of memory
    private val executor = Executors.newSingleThreadExecutor()
    private val mainThread = Handler(Looper.getMainLooper())

    init {
        channel.setMethodCallHandler(::handle)
    }

    fun close() {
        channel.setMethodCallHandler(null)
        executor.shutdown()
    }

    fun invoke(method: String) = channel.invokeMethod(method, null)

    fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        executor.execute {
            try {
                val value = work()
                mainThread.post { result.success(value) }
            } catch (e: Throwable) { // Including OutOfMemoryError
                Log.w("SendToFrame", "Request failed", e)
                mainThread.post { result.error("FAILED", e.toString(), null) }
            }
        }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "filesFolder" -> result.success(context.filesDir.path)
            "canSeeLocations" -> result.success(SharedFiles.canSeeLocations(context))
            "copy" -> inBackground(result) {
                SharedFiles.copy(context, Uri.parse(call.argument<String>("uri")!!), call.argument<String>("path")!!)
            }
            "loadStill" -> inBackground(result) {
                SharedFiles.loadStill(
                    call.argument<String>("path")!!,
                    call.argument<Boolean>("isVideo")!!,
                    call.argument<Int>("maxSize")!!,
                )
            }
            "startSending" -> {
                SendJobService.sendNow(context)
                result.success(null)
            }
            else -> if (!handleOther(call, result)) result.notImplemented()
        }
    }
}
