package dev.swar.hello_res

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.view.KeyEvent
import android.widget.RemoteViews
import com.ryanheise.audioservice.MediaButtonReceiver

class MusicWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        update(context)
    }

    companion object {
        fun update(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, MusicWidget::class.java))
            if (ids.isEmpty()) return
            val prefs = context.getSharedPreferences("widget", Context.MODE_PRIVATE)
            val playing = prefs.getBoolean("playing", false)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            fun key(code: Int): PendingIntent {
                val intent = Intent(context, MediaButtonReceiver::class.java)
                    .setAction(Intent.ACTION_MEDIA_BUTTON)
                    .putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_DOWN, code))
                return PendingIntent.getBroadcast(context, code, intent, flags)
            }
            val views = RemoteViews(context.packageName, R.layout.music_widget)
            views.setTextViewText(R.id.widget_title, prefs.getString("title","Hello Res"))
            views.setTextViewText(R.id.widget_artist, prefs.getString("artist",""))
            views.setImageViewResource(R.id.widget_toggle, if(playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play)
            views.setContentDescription(R.id.widget_toggle, if (playing) "Pause" else "Play")
            prefs.getString("cover",null)?.let { path ->
                val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(path, opts)
                opts.inJustDecodeBounds = false
                opts.inSampleSize = 1
                while (maxOf(opts.outWidth,opts.outHeight)/opts.inSampleSize > 200) opts.inSampleSize *= 2
                BitmapFactory.decodeFile(path,opts)?.let { views.setImageViewBitmap(R.id.widget_art,it) }
            }
            views.setOnClickPendingIntent(R.id.widget_root, PendingIntent.getActivity(context,0,Intent(context,MainActivity::class.java),flags))
            views.setOnClickPendingIntent(R.id.widget_toggle,key(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE))
            views.setOnClickPendingIntent(R.id.widget_next,key(KeyEvent.KEYCODE_MEDIA_NEXT))
            manager.updateAppWidget(ids,views)
        }
    }
}
