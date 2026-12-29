package io.github.skyjumpy.sendtoframe

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Sends the photos in the outbox, also after the app was closed or the phone
 * restarted. The work itself is done by `sendInBackground` in `main.dart`.
 *
 * All of this runs on the main thread, so nothing happens at the same time.
 */
class SendJobService : JobService() {
    companion object {
        private const val TAG = "SendJobService"
        private const val JOB = 1
        private const val NOTIFICATION = 1
        private const val NOTIFICATION_CHANNEL = "arrived"

        private const val MINUTE = 60_000L
        private const val QUICK_RETRIES = 5
        private const val RETRY_DELAY = 15 * MINUTE

        private var isRunning = false

        /** Something was added, or a retry requested, while the job was running. */
        private var runAgain = false
        private var failures = 0

        fun sendNow(context: Context) {
            // Scheduling it again would stop the running job
            if (isRunning) runAgain = true else schedule(context, 0)
        }

        private fun schedule(context: Context, delay: Long) {
            // Any network, because a frame may also be reached by VPN. At other
            // places the frame is just not found.
            val job = JobInfo.Builder(JOB, ComponentName(context, SendJobService::class.java))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPersisted(true)
            if (delay > 0) {
                job.setMinimumLatency(delay)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                job.setExpedited(true)
            }
            val scheduler = context.getSystemService(JobScheduler::class.java)
            if (scheduler.schedule(job.build()) == JobScheduler.RESULT_FAILURE && delay == 0L &&
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
            ) {
                // Too many urgent jobs today
                scheduler.schedule(job.setExpedited(false).build())
            }
        }
    }

    private var engine: FlutterEngine? = null
    private var channel: PhoneChannel? = null
    private var parameters: JobParameters? = null

    override fun onStartJob(params: JobParameters): Boolean {
        isRunning = true
        runAgain = false
        parameters = params
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
        val engine = FlutterEngine(applicationContext)
        this.engine = engine
        channel = PhoneChannel(applicationContext, engine.dartExecutor.binaryMessenger, ::handle)
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "sendInBackground"),
        )
        return true
    }

    /** Android wants the job to end, for example because the network is gone. */
    override fun onStopJob(params: JobParameters): Boolean {
        Log.i(TAG, "Stopped by Android")
        stopEngine()
        return true // Start again later
    }

    override fun onDestroy() {
        stopEngine()
        super.onDestroy()
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        if (call.method != "finishSending") return false
        val isSomethingLeft = call.argument<Boolean>("isSomethingLeft") ?: true
        call.argument<String>("notification")?.let { if (!MainActivity.isVisible) notify(it) }
        result.success(null)
        // Not while the engine is still busy with this call
        Handler(Looper.getMainLooper()).post { finish(isSomethingLeft) }
        return true
    }

    private fun finish(isSomethingLeft: Boolean) {
        val params = parameters ?: return // Stopped in the meantime
        stopEngine()
        jobFinished(params, false)
        failures = if (isSomethingLeft) failures + 1 else 0
        if (runAgain) {
            runAgain = false
            schedule(applicationContext, 0)
        } else if (isSomethingLeft) {
            schedule(applicationContext, if (failures <= QUICK_RETRIES) MINUTE else RETRY_DELAY)
        }
    }

    private fun stopEngine() {
        if (engine == null) return
        isRunning = false
        parameters = null
        channel?.close()
        channel = null
        engine?.destroy()
        engine = null
    }

    private fun notify(text: String) {
        val manager = getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    NOTIFICATION_CHANNEL,
                    getString(R.string.arrived),
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
            Notification.Builder(this, NOTIFICATION_CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE,
        )
        manager.notify(
            NOTIFICATION,
            builder
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(text)
                .setContentIntent(open)
                .setAutoCancel(true)
                .build(),
        )
    }
}
