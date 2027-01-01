package com.vyxorix.vynl

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Bundle
import android.view.KeyEvent
import android.widget.RemoteViews
import java.io.File

/**
 * Resizable home-screen Now Playing widget synced directly from local
 * playback state, supporting both compact (4x1) and expanded (4x2) layouts
 * with downscaled local album artwork.
 */
class VynlNowPlayingWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val title = prefs.getString(KEY_TITLE, null)
        val artist = prefs.getString(KEY_ARTIST, null)
        val artworkPath = prefs.getString(KEY_ARTWORK_PATH, null)
        val isPlaying = prefs.getBoolean(KEY_IS_PLAYING, false)
        for (appWidgetId in appWidgetIds) {
            val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
            val expanded = isExpandedWidget(options)
            appWidgetManager.updateAppWidget(
                appWidgetId,
                buildRemoteViews(context, title, artist, artworkPath, isPlaying, expanded),
            )
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val title = prefs.getString(KEY_TITLE, null)
        val artist = prefs.getString(KEY_ARTIST, null)
        val artworkPath = prefs.getString(KEY_ARTWORK_PATH, null)
        val isPlaying = prefs.getBoolean(KEY_IS_PLAYING, false)
        appWidgetManager.updateAppWidget(
            appWidgetId,
            buildRemoteViews(
                context,
                title,
                artist,
                artworkPath,
                isPlaying,
                isExpandedWidget(newOptions),
            ),
        )
    }

    companion object {
        private const val PREFS_NAME = "vynl_now_playing_widget"
        private const val KEY_TITLE = "title"
        private const val KEY_ARTIST = "artist"
        private const val KEY_ARTWORK_PATH = "artwork_path"
        private const val KEY_IS_PLAYING = "is_playing"
        private const val MAX_ARTWORK_PX = 192
        private const val EXPANDED_MIN_HEIGHT_DP = 110

        private fun isExpandedWidget(options: Bundle?): Boolean {
            if (options == null) return false
            return options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0) >=
                EXPANDED_MIN_HEIGHT_DP
        }

        fun updateFromPlayback(
            context: Context,
            title: String?,
            artist: String?,
            artworkPath: String?,
            isPlaying: Boolean,
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit()
                .putString(KEY_TITLE, title)
                .putString(KEY_ARTIST, artist)
                .putString(KEY_ARTWORK_PATH, artworkPath)
                .putBoolean(KEY_IS_PLAYING, isPlaying)
                .apply()

            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, VynlNowPlayingWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isEmpty()) return
            for (id in ids) {
                val expanded = isExpandedWidget(manager.getAppWidgetOptions(id))
                manager.updateAppWidget(
                    id,
                    buildRemoteViews(context, title, artist, artworkPath, isPlaying, expanded),
                )
            }
        }

        private fun loadLocalArtwork(path: String?): Bitmap? {
            if (path.isNullOrBlank()) return null
            return try {
                val file = File(path)
                if (!file.exists() || !file.isFile) return null
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(file.absolutePath, bounds)
                var sample = 1
                while (bounds.outWidth / sample > MAX_ARTWORK_PX ||
                    bounds.outHeight / sample > MAX_ARTWORK_PX
                ) {
                    sample *= 2
                }
                val opts = BitmapFactory.Options().apply { inSampleSize = sample }
                BitmapFactory.decodeFile(file.absolutePath, opts)
            } catch (_: Throwable) {
                null
            }
        }

        private fun buildRemoteViews(
            context: Context,
            title: String?,
            artist: String?,
            artworkPath: String?,
            isPlaying: Boolean,
            expanded: Boolean,
        ): RemoteViews {
            val layoutId =
                if (expanded) R.layout.widget_now_playing_large else R.layout.widget_now_playing
            val views = RemoteViews(context.packageName, layoutId)
            views.setTextViewText(
                R.id.widget_title,
                if (!title.isNullOrBlank()) title else context.getString(R.string.widget_idle_title),
            )
            views.setTextViewText(
                R.id.widget_artist,
                if (!artist.isNullOrBlank()) artist else context.getString(R.string.widget_idle_subtitle),
            )
            val art = loadLocalArtwork(artworkPath)
            if (art != null) {
                views.setImageViewBitmap(R.id.widget_icon, art)
                views.setInt(R.id.widget_icon, "setColorFilter", 0)
            } else {
                views.setImageViewResource(R.id.widget_icon, R.drawable.ic_stat_vynl)
                views.setInt(R.id.widget_icon, "setColorFilter", 0xFFE4734A.toInt())
            }
            views.setImageViewResource(
                R.id.widget_play_pause,
                if (isPlaying) {
                    android.R.drawable.ic_media_pause
                } else {
                    android.R.drawable.ic_media_play
                },
            )

            val openIntent =
                Intent(Intent.ACTION_VIEW, Uri.parse("vynl://player")).apply {
                    setClass(context, MainActivity::class.java)
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                }
            val openPending =
                PendingIntent.getActivity(
                    context,
                    100,
                    openIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
            views.setOnClickPendingIntent(R.id.widget_root, openPending)

            if (expanded) {
                views.setOnClickPendingIntent(
                    R.id.widget_previous,
                    mediaButtonPendingIntent(context, 103, KeyEvent.KEYCODE_MEDIA_PREVIOUS),
                )
            }
            views.setOnClickPendingIntent(
                R.id.widget_play_pause,
                mediaButtonPendingIntent(context, 101, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE),
            )
            views.setOnClickPendingIntent(
                R.id.widget_next,
                mediaButtonPendingIntent(context, 102, KeyEvent.KEYCODE_MEDIA_NEXT),
            )
            return views
        }

        private fun mediaButtonPendingIntent(
            context: Context,
            requestCode: Int,
            keyCode: Int,
        ): PendingIntent {
            val intent =
                Intent(Intent.ACTION_MEDIA_BUTTON).apply {
                    setPackage(context.packageName)
                    putExtra(
                        Intent.EXTRA_KEY_EVENT,
                        KeyEvent(KeyEvent.ACTION_DOWN, keyCode),
                    )
                }
            return PendingIntent.getBroadcast(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
    }
}
