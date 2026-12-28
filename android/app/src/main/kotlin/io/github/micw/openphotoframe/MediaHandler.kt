package io.github.micw.openphotoframe

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors

/** Reads HEIC pictures and first frames of videos, which Flutter can't do by itself. */
class MediaHandler {
    companion object {
        private const val TAG = "MediaHandler"
        private const val CHANNEL = "io.github.micw.openphotoframe/media"
        private const val JPEG_QUALITY = 92

        /** Pixels per second that decoding without video hardware can manage (720p at 30 fps). */
        private const val MAX_SOFTWARE_PIXEL_RATE = 1280.0 * 720 * 31
    }

    // One at a time, because each decoded picture needs several megabytes
    private val executor = Executors.newSingleThreadExecutor()
    private val mainThread = Handler(Looper.getMainLooper())

    fun configureChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            val path = call.argument<String>("path")
            val maxSize = call.argument<Int>("maxSize")
            if (path == null || maxSize == null) {
                result.error("INVALID_ARGUMENT", "path and maxSize are required", null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "loadVideoStill" -> run(path, result) { loadVideoStill(path, maxSize) }
                "loadHeic" -> run(path, result) {
                    loadHeic(path, maxSize, call.argument<Int>("orientation") ?: 1)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun run(path: String, result: MethodChannel.Result, load: () -> Bitmap) {
        executor.execute {
            try {
                val bitmap = load()
                val jpeg = ByteArrayOutputStream()
                bitmap.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, jpeg)
                bitmap.recycle()
                mainThread.post { result.success(jpeg.toByteArray()) }
            } catch (e: Throwable) { // Including OutOfMemoryError
                Log.w(TAG, "Cannot show $path", e)
                mainThread.post { result.error("CANNOT_SHOW", e.toString(), null) }
            }
        }
    }

    private fun loadVideoStill(path: String, maxSize: Int): Bitmap {
        checkPlayable(path)
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(path)
            val frame = retriever.getFrameAtTime(0) ?: throw IOException("No picture in the video")
            return fit(frame, maxSize, Matrix())
        } finally {
            retriever.release()
        }
    }

    /**
     * Throws if no decoder of this device can play the video smoothly. Trying
     * it anyway would stutter or exhaust the memory of a small photo frame.
     */
    private fun checkPlayable(path: String) {
        val format = readVideoFormat(path)
        val mime = format.getString(MediaFormat.KEY_MIME)!!
        val width = format.getInteger(MediaFormat.KEY_WIDTH)
        val height = format.getInteger(MediaFormat.KEY_HEIGHT)
        // Phones record at slightly varying rates, such as 30.02
        val frameRate = format.number(MediaFormat.KEY_FRAME_RATE)?.toDouble()
        val profile = format.number(MediaFormat.KEY_PROFILE)?.toInt()

        val playable = MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos.any { codec ->
            if (codec.isEncoder || codec.supportedTypes.none { it.equals(mime, ignoreCase = true) }) {
                return@any false
            }
            val capabilities = codec.getCapabilitiesForType(mime)
            val video = capabilities.videoCapabilities ?: return@any false
            // Decoders often list only landscape sizes, although they can play
            // upright videos of the same size (ExoPlayer assumes this as well)
            val hasSizeAndRate = isSizeAndRateSupported(video, width, height, frameRate) ||
                (width < height && isSizeAndRateSupported(video, height, width, frameRate))
            // Only HEVC videos of phones come in a format (10 bit) that is
            // often missing. For the others the profile is not reliable.
            val hasProfile = profile == null || mime != MediaFormat.MIMETYPE_VIDEO_HEVC ||
                capabilities.profileLevels.any { it.profile == profile }
            val isFastEnough = !isSoftware(codec) ||
                width.toDouble() * height * (frameRate ?: 30.0) <= MAX_SOFTWARE_PIXEL_RATE

            hasSizeAndRate && hasProfile && isFastEnough
        }
        if (!playable) {
            throw IOException("No suitable decoder for $mime ${width}x$height, $frameRate fps, profile $profile")
        }
    }

    private fun isSizeAndRateSupported(
        video: MediaCodecInfo.VideoCapabilities,
        width: Int,
        height: Int,
        frameRate: Double?,
    ): Boolean {
        val alignedWidth = alignUp(width, video.widthAlignment)
        val alignedHeight = alignUp(height, video.heightAlignment)
        return if (frameRate == null || frameRate <= 31) {
            video.isSizeSupported(alignedWidth, alignedHeight)
        } else {
            video.areSizeAndRateSupported(alignedWidth, alignedHeight, frameRate)
        }
    }

    private fun readVideoFormat(path: String): MediaFormat {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(path)
            return (0 until extractor.trackCount)
                .map { extractor.getTrackFormat(it) }
                .firstOrNull { it.getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true }
                ?: throw IOException("Not a video")
        } finally {
            extractor.release()
        }
    }

    private fun MediaFormat.number(key: String): Number? {
        if (!containsKey(key)) return null
        return try {
            getInteger(key)
        } catch (e: ClassCastException) {
            getFloat(key)
        }
    }

    private fun alignUp(value: Int, alignment: Int) = (value + alignment - 1) / alignment * alignment

    private fun isSoftware(codec: MediaCodecInfo): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) return codec.isSoftwareOnly
        val name = codec.name.lowercase()
        return name.startsWith("omx.google.") || name.startsWith("c2.android.")
    }

    private fun loadHeic(path: String, maxSize: Int, orientation: Int): Bitmap {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            // Applies the orientation by itself
            return ImageDecoder.decodeBitmap(ImageDecoder.createSource(File(path))) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetSampleSize(sampleSize(info.size.width, info.size.height, maxSize))
            }.let { fit(it, maxSize, Matrix()) }
        }

        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, options)
        if (options.outWidth <= 0 || options.outHeight <= 0) throw IOException("Unknown picture format")
        options.inJustDecodeBounds = false
        options.inSampleSize = sampleSize(options.outWidth, options.outHeight, maxSize)
        val bitmap = BitmapFactory.decodeFile(path, options) ?: throw IOException("Picture not readable")
        return fit(bitmap, maxSize, orientationMatrix(orientation))
    }

    /** Largest power of two that keeps the picture at least [maxSize] large. */
    private fun sampleSize(width: Int, height: Int, maxSize: Int): Int {
        var size = 1
        while (maxOf(width, height) / (size * 2) >= maxSize) size *= 2
        return size
    }

    private fun orientationMatrix(orientation: Int) = Matrix().apply {
        when (orientation) { // As defined by EXIF
            2 -> postScale(-1f, 1f)
            3 -> postRotate(180f)
            4 -> postScale(1f, -1f)
            5 -> { postRotate(90f); postScale(-1f, 1f) }
            6 -> postRotate(90f)
            7 -> { postRotate(270f); postScale(-1f, 1f) }
            8 -> postRotate(270f)
        }
    }

    /** Applies [matrix] and shrinks the picture to [maxSize] if it is larger. */
    private fun fit(bitmap: Bitmap, maxSize: Int, matrix: Matrix): Bitmap {
        val scale = maxSize.toFloat() / maxOf(bitmap.width, bitmap.height)
        if (scale < 1f) matrix.postScale(scale, scale)
        if (matrix.isIdentity) return bitmap
        val result = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
        if (result !== bitmap) bitmap.recycle()
        return result
    }
}
