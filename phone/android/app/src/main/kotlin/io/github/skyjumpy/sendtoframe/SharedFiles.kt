package io.github.skyjumpy.sendtoframe

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.media.ExifInterface
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Log
import android.webkit.MimeTypeMap
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.InputStream

/** Reads the photos and videos that other apps share. */
object SharedFiles {
    private const val TAG = "SharedFiles"

    /** Android 10 and newer remove the location from photos for apps without this permission. */
    fun canSeeLocations(context: Context) =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            context.checkSelfPermission(Manifest.permission.ACCESS_MEDIA_LOCATION) ==
            PackageManager.PERMISSION_GRANTED

    fun describe(context: Context, uri: Uri): Map<String, Any?> {
        var name: String? = null
        var modified: Long? = null
        try {
            context.contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                if (!cursor.moveToFirst()) return@use
                fun number(column: String): Long? {
                    val index = cursor.getColumnIndex(column)
                    return if (index < 0 || cursor.isNull(index)) null else cursor.getLong(index).takeIf { it > 0 }
                }
                val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (index >= 0) name = cursor.getString(index)
                modified = number("datetaken")
                    ?: number("last_modified")
                    ?: number("date_modified")?.let { it * 1000 }
            }
        } catch (e: Exception) { // Whatever the other app throws
            Log.w(TAG, "No details about a shared file", e)
        }
        var fullName = name?.takeIf { it.isNotBlank() } ?: "photo"
        if (!fullName.contains('.')) {
            val type = context.contentResolver.getType(uri)
            val extension = MimeTypeMap.getSingleton().getExtensionFromMimeType(type) ?: "jpg"
            fullName = "$fullName.$extension"
        }
        return mapOf("uri" to uri.toString(), "name" to fullName, "modified" to modified)
    }

    /** Copies a file without changing it. Returns whether it has a location. */
    fun copy(context: Context, uri: Uri, path: String): Boolean {
        open(context, uri).use { input ->
            FileOutputStream(path).use { output -> input.copyTo(output, 256 * 1024) }
        }
        return try {
            ExifInterface(path).getLatLong(FloatArray(2))
        } catch (e: Exception) { // Videos, and types this Android version can't read
            false
        }
    }

    private fun open(context: Context, uri: Uri): InputStream {
        val resolver = context.contentResolver
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
            uri.authority == MediaStore.AUTHORITY &&
            canSeeLocations(context)
        ) {
            try {
                resolver.openInputStream(MediaStore.setRequireOriginal(uri))?.let { return it }
            } catch (e: Exception) {
                // The other app may have allowed only the address without this addition
                Log.w(TAG, "No access to the original", e)
            }
        }
        return resolver.openInputStream(uri) ?: throw IOException("No content")
    }

    fun loadStill(path: String, isVideo: Boolean, maxSize: Int): ByteArray {
        val bitmap = shrink(if (isVideo) loadFrame(path) else loadPicture(path, maxSize), maxSize)
        val jpeg = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 88, jpeg)
        bitmap.recycle()
        return jpeg.toByteArray()
    }

    private fun loadFrame(path: String): Bitmap {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(path)
            return retriever.getFrameAtTime(0) ?: throw IOException("No picture in the video")
        } finally {
            retriever.release()
        }
    }

    private fun loadPicture(path: String, maxSize: Int): Bitmap {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            return ImageDecoder.decodeBitmap(ImageDecoder.createSource(File(path))) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetSampleSize(sampleSize(info.size.width, info.size.height, maxSize))
            }
        }
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, options)
        options.inJustDecodeBounds = false
        options.inSampleSize = sampleSize(options.outWidth, options.outHeight, maxSize)
        return BitmapFactory.decodeFile(path, options) ?: throw IOException("Picture not readable")
    }

    /** Largest power of two that keeps the picture at least [maxSize] large. */
    private fun sampleSize(width: Int, height: Int, maxSize: Int): Int {
        var size = 1
        while (maxOf(width, height) / (size * 2) >= maxSize) size *= 2
        return size
    }

    private fun shrink(bitmap: Bitmap, maxSize: Int): Bitmap {
        val scale = maxSize.toFloat() / maxOf(bitmap.width, bitmap.height)
        if (scale >= 1f) return bitmap
        val width = (bitmap.width * scale).toInt().coerceAtLeast(1)
        val height = (bitmap.height * scale).toInt().coerceAtLeast(1)
        val result = Bitmap.createScaledBitmap(bitmap, width, height, true)
        if (result !== bitmap) bitmap.recycle()
        return result
    }
}
