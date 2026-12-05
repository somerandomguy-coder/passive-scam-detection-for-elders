package au.pausentry.pausentry

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/**
 * Quick Settings tile "Is this a scam?". One tap: the shade closes and
 * "Check my screen" starts (ScreenCheckActivity). Nothing runs until the
 * user taps it.
 */
class ScreenCheckTile : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        qsTile?.apply {
            label = "Is this a scam?"
            if (Build.VERSION.SDK_INT >= 29) subtitle = "Check my screen"
            state = Tile.STATE_INACTIVE
            updateTile()
        }
    }

    override fun onTileAdded() {
        super.onTileAdded()
        ScreenCheckHelper.prefs(this).edit().putBoolean(ScreenCheckHelper.TILE_ADDED, true).apply()
    }

    override fun onTileRemoved() {
        super.onTileRemoved()
        ScreenCheckHelper.prefs(this).edit().putBoolean(ScreenCheckHelper.TILE_ADDED, false).apply()
    }

    override fun onClick() {
        super.onClick()
        if (isLocked) unlockAndRun { start() } else start()
    }

    private fun start() {
        val i = Intent(this, ScreenCheckActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(PendingIntent.getActivity(this, 0, i,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(i)
        }
    }
}
