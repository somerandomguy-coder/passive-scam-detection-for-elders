package au.pausentry.pausentry

import android.app.Activity
import android.content.Intent
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Bundle
import android.util.DisplayMetrics
import android.view.WindowInsets

/**
 * "Check my screen", started from the Quick Settings tile or the helper
 * notification while the user is looking at a message in another app.
 *
 * This activity is invisible (no content, transparent), so the user's
 * message stays on screen. It asks Android's own screen-capture prompt
 * EVERY time (the user must tap Start), takes one picture
 * (ScreenCaptureService), starts reading its words on the phone
 * (ScreenReader), then opens Pausentry to show the verdict.
 * If the user says no, nothing happens and they are back in their app.
 */
class ScreenCheckActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState != null) return
        val mpm = getSystemService(MediaProjectionManager::class.java)
        // Android 14+: ask for the whole screen straight away, so the user
        // isn't asked to choose an app first.
        val ask = if (Build.VERSION.SDK_INT >= 34) {
            mpm.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay())
        } else {
            mpm.createScreenCaptureIntent()
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(ask, REQ_CAPTURE)
        } catch (_: Exception) {
            finish()
        }
    }

    @Deprecated("Framework callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_CAPTURE) return
        if (resultCode != RESULT_OK || data == null) {
            finish() // the user said no: back to their app, nothing kept
            return
        }
        val (w, h, dpi) = screenSize()
        val (top, bottom) = systemBars()
        ScreenReader.begin()
        ScreenCaptureService.onFrame = { bmp ->
            if (bmp == null) ScreenReader.fail("no_capture") else ScreenReader.read(bmp)
            openVerdict()
        }
        try {
            ScreenCaptureService.start(this, resultCode, data, w, h, dpi, top, bottom)
        } catch (_: Exception) {
            ScreenCaptureService.onFrame = null
            ScreenReader.fail("no_capture")
            openVerdict()
        }
    }

    /** Opens Pausentry's verdict screen; the words follow in memory. */
    private fun openVerdict() {
        startActivity(Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra(MessageCheckNotifications.EXTRA_OPEN, OPEN_SCREEN))
        finish()
        @Suppress("DEPRECATION")
        overridePendingTransition(0, 0)
    }

    private fun screenSize(): Triple<Int, Int, Int> {
        val dm = DisplayMetrics()
        @Suppress("DEPRECATION")
        windowManager.defaultDisplay.getRealMetrics(dm)
        return Triple(dm.widthPixels, dm.heightPixels, dm.densityDpi)
    }

    /** Status bar (top) and navigation bar (bottom) heights, to crop. */
    private fun systemBars(): Pair<Int, Int> {
        if (Build.VERSION.SDK_INT >= 30) {
            val i = windowManager.currentWindowMetrics.windowInsets
                .getInsetsIgnoringVisibility(
                    WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
            return i.top to i.bottom
        }
        fun dimen(name: String): Int {
            val id = resources.getIdentifier(name, "dimen", "android")
            return if (id > 0) resources.getDimensionPixelSize(id) else 0
        }
        return dimen("status_bar_height") to dimen("navigation_bar_height")
    }

    companion object {
        const val OPEN_SCREEN = "screen"
        private const val REQ_CAPTURE = 7401
    }
}
