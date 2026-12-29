package io.github.skyjumpy.sendtoframe

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Takes photos from the share menu, and links from the upload page of a frame. */
class MainActivity : FlutterActivity() {
    companion object {
        private const val PERMISSION_REQUEST = 1

        /** No notification is needed while the user sees what happens. */
        var isVisible = false
            private set
    }

    private var channel: PhoneChannel? = null
    private var sharedUris: List<Uri>? = null
    private var link: String? = null
    private var permissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Android repeats the last intent when it restores the app
        val isRepeated = savedInstanceState != null ||
            (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        if (!isRepeated) read(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        read(intent)
        channel?.invoke("newIntent")
    }

    override fun onStart() {
        super.onStart()
        isVisible = true
    }

    override fun onStop() {
        isVisible = false
        super.onStop()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = PhoneChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger, ::handle)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.close()
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Suppress("DEPRECATION") // The replacements need Android 13
    private fun read(intent: Intent) {
        when (intent.action) {
            Intent.ACTION_SEND ->
                sharedUris = listOfNotNull(intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
            Intent.ACTION_SEND_MULTIPLE ->
                sharedUris = intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.filterNotNull()
            Intent.ACTION_VIEW -> link = intent.dataString
        }
    }

    /** Returns false for calls that have nothing to do with this activity. */
    private fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "takeSharedFiles" -> {
                val uris = sharedUris
                sharedUris = null
                if (uris == null) {
                    result.success(null)
                } else {
                    channel?.inBackground(result) {
                        uris.filter(::isFromOtherApp).map { SharedFiles.describe(applicationContext, it) }
                    }
                }
            }
            "takeLink" -> {
                result.success(link)
                link = null
            }
            "askForPermissions" -> askForPermissions(result)
            else -> return false
        }
        return true
    }

    /** Another app must not make this one send its own files, such as the keys of the frames. */
    private fun isFromOtherApp(uri: Uri) =
        uri.scheme == "content" && uri.authority?.startsWith(packageName) != true

    private fun askForPermissions(result: MethodChannel.Result) {
        val permissions = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            permissions += Manifest.permission.READ_MEDIA_IMAGES
            permissions += Manifest.permission.POST_NOTIFICATIONS
        } else {
            permissions += Manifest.permission.READ_EXTERNAL_STORAGE
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            permissions += Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            permissions += Manifest.permission.ACCESS_MEDIA_LOCATION
        }
        permissionResult?.success(false)
        permissionResult = result
        requestPermissions(permissions.toTypedArray(), PERMISSION_REQUEST)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PERMISSION_REQUEST) return
        permissionResult?.success(SharedFiles.canSeeLocations(this))
        permissionResult = null
    }
}
