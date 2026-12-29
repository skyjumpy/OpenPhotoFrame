package io.github.micw.openphotoframe

import android.app.PendingIntent
import android.app.admin.DevicePolicyManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

/**
 * Installs updates that the app has downloaded, via Flutter Method Channel.
 *
 * [installApk] uses Android's [PackageInstaller]. As Device Owner it installs
 * silently, otherwise Android asks the user. [installApkAsRoot] is for rooted
 * frames on which Android's question doesn't work.
 *
 * Installing as root is based on the fork by ferni7
 * (https://github.com/ferni7/OpenPhotoFrame, GPL-3.0).
 */
class UpdaterHandler(private val context: Context) {
    companion object {
        private const val TAG = "UpdaterHandler"
        private const val CHANNEL = "io.github.micw.openphotoframe/updater"
        private const val INSTALL_ACTION = "io.github.micw.openphotoframe.INSTALL_STATUS"
        private const val PREFS_NAME = "updater"
        private const val RESTART_KEY = "restart_after_update"
        private val SU_PATHS = listOf(
            "/system/xbin/su", "/system/bin/su", "/sbin/su", "/su/bin/su", "/vendor/bin/su"
        )

        /** Whether an update from within the app was running. Forgets it. */
        fun takeRestartRequest(context: Context): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val requested = prefs.getBoolean(RESTART_KEY, false)
            if (requested) prefs.edit().remove(RESTART_KEY).apply()
            return requested
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var statusReceiverRegistered = false

    /** The installation that Android is working on or asking about. */
    private var sessionId: Int? = null
    private var pendingResult: MethodChannel.Result? = null

    fun configureChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isDeviceOwner" -> result.success(isDeviceOwner())
                "getSupportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
                "hasRoot" -> result.success(findSu() != null)
                "inspectApk" -> inspectApk(call.argument<String>("path")!!, result)
                "installApk" -> installApk(call.argument<String>("path")!!, result)
                "installApkAsRoot" -> installApkAsRoot(call.argument<String>("path")!!, result)
                "cancelInstall" -> {
                    cancelInstall()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun isDeviceOwner(): Boolean {
        return try {
            val manager = context.getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
            manager.isDeviceOwnerApp(context.packageName)
        } catch (e: Exception) {
            Log.w(TAG, "isDeviceOwner check failed", e)
            false
        }
    }

    private fun findSu(): String? = SU_PATHS.firstOrNull { File(it).exists() }

    /** Runs [work] in the background, because it reads the whole APK. */
    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            try {
                val value = work()
                mainHandler.post { result.success(value) }
            } catch (e: Exception) {
                Log.e(TAG, "Updater call failed", e)
                mainHandler.post { result.error("UPDATER_FAILED", e.message, null) }
            }
        }.start()
    }

    // GET_SIGNATURES works for APK files on every Android version, unlike its
    // successor. It is safe here: all signers must be the same, and Android
    // checks the signature again during the installation.
    @Suppress("DEPRECATION")
    private fun inspectApk(path: String, result: MethodChannel.Result) = inBackground(result) {
        val manager = context.packageManager
        val apk = manager.getPackageArchiveInfo(path, PackageManager.GET_SIGNATURES)
        val own = manager.getPackageInfo(context.packageName, PackageManager.GET_SIGNATURES)
        val apkSigners = apk?.signatures?.toSet().orEmpty()
        apk?.let {
            mapOf(
                "isThisApp" to (it.packageName == context.packageName),
                "isSignedLikeThisApp" to
                    (apkSigners.isNotEmpty() && apkSigners == own.signatures?.toSet()),
                "versionName" to it.versionName,
            )
        }
    }

    private fun outcome(name: String, message: String? = null) =
        mapOf("outcome" to name, "message" to message)

    private fun setRestartRequest(requested: Boolean) {
        // Written at once, because the update ends this process
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit().putBoolean(RESTART_KEY, requested).commit()
    }

    /** Answers the pending [installApk] call. */
    private fun finishInstall(outcome: Map<String, String?>) {
        sessionId = null
        setRestartRequest(false)
        pendingResult?.success(outcome)
        pendingResult = null
    }

    private fun cancelInstall() {
        val id = sessionId ?: return
        finishInstall(outcome("cancelled"))
        try {
            context.packageManager.packageInstaller.abandonSession(id)
        } catch (e: Exception) {
            Log.w(TAG, "Could not abandon session $id", e)
        }
    }

    private fun installApk(path: String, result: MethodChannel.Result) {
        cancelInstall()
        registerStatusReceiverOnce()
        pendingResult = result
        val installer = context.packageManager.packageInstaller
        val id = try {
            installer.createSession(
                PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
            )
        } catch (e: Exception) {
            Log.e(TAG, "createSession failed", e)
            finishInstall(outcome("failed", e.message))
            return
        }
        sessionId = id
        setRestartRequest(true)
        Thread {
            try {
                installer.openSession(id).use { session ->
                    val apk = File(path)
                    session.openWrite("package", 0, apk.length()).use { out ->
                        apk.inputStream().use { input -> input.copyTo(out) }
                        session.fsync(out)
                    }
                    val intent = Intent(INSTALL_ACTION).setPackage(context.packageName)
                    val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                    } else {
                        PendingIntent.FLAG_UPDATE_CURRENT
                    }
                    session.commit(PendingIntent.getBroadcast(context, id, intent, flags).intentSender)
                }
                Log.i(TAG, "Install session $id committed")
            } catch (e: Exception) {
                Log.e(TAG, "installApk failed", e)
                mainHandler.post { if (sessionId == id) finishInstall(outcome("failed", e.message)) }
            }
        }.start()
    }

    /**
     * Installs with `pm install` as root. On success Android ends this process
     * to replace the package, so the result usually never arrives.
     *
     * The root shell also starts the app again, in case Android doesn't tell
     * the stopped app that it was replaced. It first moves into the root
     * cpuacct cgroup, because Android kills the whole process group of the app
     * (/acct/uid_N/pid_N) when it replaces the package. Output goes to a file,
     * since the pipe to this process breaks when the app dies. `sync` flushes
     * the new package to storage, in case the frame loses power soon after.
     */
    private fun installApkAsRoot(path: String, result: MethodChannel.Result) {
        cancelInstall()
        inBackground(result) {
            val su = findSu() ?: return@inBackground outcome("failed", "su not found")
            // Some versions of su take "-c command", others "user command"
            val prefix = listOf(listOf(su, "-c"), listOf(su, "0", "sh", "-c"))
                .firstOrNull { run(it + "id").contains("uid=0") }
                ?: return@inBackground outcome("failed", "Root access was refused")

            val slideshow = if (SlideshowIntent.isHomeApp(context)) {
                "-a ${Intent.ACTION_MAIN} -c ${Intent.CATEGORY_HOME}"
            } else {
                "-n ${context.packageName}/${MainActivity::class.java.name}"
            }
            val copy = "/data/local/tmp/openphotoframe-update.apk"
            val log = "/data/local/tmp/openphotoframe-update.log"
            val script = """
                echo $$ > /acct/cgroup.procs 2>/dev/null
                { cp '$path' $copy && chmod 644 $copy && pm install -r $copy; } > $log 2>&1
                rm -f $copy
                sync
                if grep -q Success $log; then
                    sleep 3
                    am start $slideshow > /dev/null 2>&1
                fi
                cat $log
            """.trimIndent()
            setRestartRequest(true)
            val output = run(prefix + script)
            if (output.contains("Success")) {
                outcome("installed")
            } else {
                setRestartRequest(false)
                outcome("failed", output)
            }
        }
    }

    /** Runs [command] and returns what it printed. */
    private fun run(command: List<String>): String = try {
        val process = ProcessBuilder(command).redirectErrorStream(true).start()
        process.outputStream.close()
        val output = process.inputStream.bufferedReader().readText().trim()
        process.waitFor()
        output
    } catch (e: IOException) {
        Log.w(TAG, "${command.first()} failed", e)
        e.message.orEmpty()
    }

    private fun registerStatusReceiverOnce() {
        if (statusReceiverRegistered) return
        statusReceiverRegistered = true

        val receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context, intent: Intent) {
                // Ignore installations that were given up
                if (intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1) != sessionId) return
                val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
                when (val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -999)) {
                    PackageInstaller.STATUS_PENDING_USER_ACTION -> askUser(intent)
                    PackageInstaller.STATUS_SUCCESS -> finishInstall(outcome("installed"))
                    PackageInstaller.STATUS_FAILURE_ABORTED -> finishInstall(outcome("cancelled", message))
                    else -> {
                        Log.w(TAG, "Install status=$status msg=$message")
                        finishInstall(outcome("failed", message ?: "Status $status"))
                    }
                }
            }
        }

        val filter = IntentFilter(INSTALL_ACTION)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            context.registerReceiver(receiver, filter)
        }
    }

    /** Opens Android's install question. */
    private fun askUser(status: Intent) {
        @Suppress("DEPRECATION")
        val question = status.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
        try {
            context.startActivity(question!!.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: Exception) {
            Log.e(TAG, "Could not open the install question", e)
            val id = sessionId
            finishInstall(outcome("failed", e.message))
            if (id != null) context.packageManager.packageInstaller.abandonSession(id)
        }
    }
}
