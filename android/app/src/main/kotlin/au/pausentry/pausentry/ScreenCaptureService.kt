package au.pausentry.pausentry

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.Image
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper

/**
 * Takes ONE picture of the screen, then stops.
 *
 * DECISION: screen capture is outside docs/01 §8 ("screenshot ... beyond
 * optional OCR" is out of scope). The one-button experiment allows it only
 * as an explicit user action EACH time: the user taps "Check my screen",
 * then taps Start on Android's own screen-capture prompt. We grab a single
 * frame, stop the capture at once, and the picture lives in memory only:
 * it is read on the phone (ScreenReader) and recycled. Never saved, logged
 * or sent. Not an accessibility service, no overlay, no call audio.
 *
 * Android 14+ requires a foreground service of type mediaProjection while
 * capturing, so this runs for about a second with a quiet notification.
 */
class ScreenCaptureService : Service() {
    private val main = Handler(Looper.getMainLooper())
    private var projection: MediaProjection? = null
    private var display: VirtualDisplay? = null
    private var reader: ImageReader? = null
    private var latest: Image? = null
    private var finished = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        goForeground()
        val data: Intent? = intent?.let {
            if (Build.VERSION.SDK_INT >= 33) it.getParcelableExtra(EXTRA_DATA, Intent::class.java)
            else @Suppress("DEPRECATION") it.getParcelableExtra(EXTRA_DATA)
        }
        val code = intent?.getIntExtra(EXTRA_CODE, 0) ?: 0
        if (data == null) {
            finish(null)
            return START_NOT_STICKY
        }
        val mpm = getSystemService(MediaProjectionManager::class.java)
        val p = try { mpm.getMediaProjection(code, data) } catch (_: Exception) { null }
        if (p == null) {
            finish(null)
            return START_NOT_STICKY
        }
        projection = p
        capture(p,
            intent.getIntExtra(EXTRA_WIDTH, 0), intent.getIntExtra(EXTRA_HEIGHT, 0),
            intent.getIntExtra(EXTRA_DPI, 0),
            intent.getIntExtra(EXTRA_CROP_TOP, 0), intent.getIntExtra(EXTRA_CROP_BOTTOM, 0))
        return START_NOT_STICKY
    }

    private fun capture(p: MediaProjection, w: Int, h: Int, dpi: Int, top: Int, bottom: Int) {
        if (w <= 0 || h <= 0 || dpi <= 0) {
            finish(null)
            return
        }
        // Android 14+: a callback must be registered before capturing.
        p.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() {
                if (!finished) finish(null)
            }
        }, main)
        val r = ImageReader.newInstance(w, h, PixelFormat.RGBA_8888, 3)
        reader = r
        r.setOnImageAvailableListener({ ir ->
            val img = try { ir.acquireLatestImage() } catch (_: Exception) { null }
            if (img != null) {
                latest?.close()
                latest = img
            }
        }, main)
        display = try {
            p.createVirtualDisplay("pausentry-check", w, h, dpi,
                DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, r.surface, null, main)
        } catch (_: Exception) {
            null
        }
        if (display == null) {
            finish(null)
            return
        }
        // Let Android's prompt fade away first, so we read the message, not
        // the prompt. Then take the newest frame.
        var tries = 0
        fun grab() {
            if (finished) return
            val img = latest
            if (img == null && tries++ < 10) {
                main.postDelayed({ grab() }, 200)
                return
            }
            latest = null
            val bmp = img?.let { toBitmap(it, w, h, top, bottom) }
            img?.close()
            finish(bmp)
        }
        main.postDelayed({ grab() }, SETTLE_MS)
    }

    /** Copies the frame, without the status bar and navigation bar. */
    private fun toBitmap(img: Image, w: Int, h: Int, top: Int, bottom: Int): Bitmap? = try {
        val plane = img.planes[0]
        val pixelStride = plane.pixelStride
        val rowPadding = plane.rowStride - pixelStride * w
        val full = Bitmap.createBitmap(w + rowPadding / pixelStride, h, Bitmap.Config.ARGB_8888)
        full.copyPixelsFromBuffer(plane.buffer)
        val t = top.coerceIn(0, h / 4)
        val b = bottom.coerceIn(0, h / 4)
        val out = Bitmap.createBitmap(full, 0, t, w, h - t - b)
        if (out !== full) full.recycle()
        out
    } catch (_: Exception) {
        null
    }

    /** Stops the capture at once and hands over the picture (or null). */
    private fun finish(bmp: Bitmap?) {
        if (finished) return
        finished = true
        main.removeCallbacksAndMessages(null)
        latest?.close()
        latest = null
        try { display?.release() } catch (_: Exception) {}
        display = null
        try { projection?.stop() } catch (_: Exception) {}
        projection = null
        try { reader?.close() } catch (_: Exception) {}
        reader = null
        val cb = onFrame
        onFrame = null
        if (cb != null) cb(bmp) else bmp?.recycle()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun goForeground() {
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL,
            "Checking your screen", NotificationManager.IMPORTANCE_LOW).apply {
            description = "Shows for a second while Pausentry looks at your screen once."
            setShowBadge(false)
        })
        val n = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_pausentry)
            .setContentTitle("Looking at your screen once")
            .setContentText("It stays on this phone and is not saved.")
            .setOngoing(true)
            .build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTIFICATION_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(NOTIFICATION_ID, n)
        }
    }

    override fun onDestroy() {
        if (!finished) finish(null)
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "screen_check_now"
        private const val NOTIFICATION_ID = 7301
        private const val SETTLE_MS = 700L
        private const val EXTRA_CODE = "code"
        private const val EXTRA_DATA = "data"
        private const val EXTRA_WIDTH = "w"
        private const val EXTRA_HEIGHT = "h"
        private const val EXTRA_DPI = "dpi"
        private const val EXTRA_CROP_TOP = "top"
        private const val EXTRA_CROP_BOTTOM = "bottom"

        /** Gets the one picture (null if it failed). Main thread. */
        var onFrame: ((Bitmap?) -> Unit)? = null

        fun start(
            ctx: Context, code: Int, data: Intent,
            w: Int, h: Int, dpi: Int, cropTop: Int, cropBottom: Int,
        ) {
            ctx.startForegroundService(Intent(ctx, ScreenCaptureService::class.java)
                .putExtra(EXTRA_CODE, code).putExtra(EXTRA_DATA, data)
                .putExtra(EXTRA_WIDTH, w).putExtra(EXTRA_HEIGHT, h).putExtra(EXTRA_DPI, dpi)
                .putExtra(EXTRA_CROP_TOP, cropTop).putExtra(EXTRA_CROP_BOTTOM, cropBottom))
        }
    }
}
