package com.vyxorix.vynl

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.KeyEvent
import android.widget.RemoteViews

/**
 * Home-screen Now Playing widget synced directly from local playback state.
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
        val isPlaying = prefs.getBoolean(KEY_IS_PLAYING, false)
        for (appWidgetId in appWidgetIds) {
            appWidgetManager.updateAppWidget(
                appWidgetId,
                buildRemoteViews(context, title, artist, isPlaying),
            )
        }
    }

    companion object {
        private const val PREFS_NAME = "vynl_now_playing_widget"
        private const val KEY_TITLE = "title"
        private const val KEY_ARTIST = "artist"
        private const val KEY_IS_PLAYING = "is_playing"

        fun updateFromPlayback(
            context: Context,
            title: String?,
            artist: String?,
            isPlaying: Boolean,
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit()
                .putString(KEY_TITLE, title)
                .putString(KEY_ARTIST, artist)
                .putBoolean(KEY_IS_PLAYING, isPlaying)
                .apply()

            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, VynlNowPlayingWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isEmpty()) return
            val views = buildRemoteViews(context, title, artist, isPlaying)
            for (id in ids) {
                manager.updateAppWidget(id, views)
            }
        }

        private fun buildRemoteViews(
            context: Context,
            title: String?,
            artist: String?,
            isPlaying: Boolean,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_now_playing)
            views.setTextViewText(
                R.id.widget_title,
                if (!title.isNullOrBlank()) title else context.getString(R.string.widget_idle_title),
            )
            views.setTextViewText(
                R.id.widget_artist,
                if (!artist.isNullOrBlank()) artist else context.getString(R.string.widget_idle_subtitle),
            )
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
