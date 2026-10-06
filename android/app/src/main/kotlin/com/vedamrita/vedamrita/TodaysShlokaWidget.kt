package com.vedamrita.vedamrita

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * The "Today's Shloka" home screen widget.
 *
 * ## Why it renders from stored text rather than asking the app
 *
 * A widget is drawn by the launcher, in the launcher's process, at moments the
 * app has no say over — a reboot, a resize, a wallpaper change. There is no
 * Flutter engine running at that point and starting one to draw a card would
 * be both slow and, on most devices, forbidden from the background.
 *
 * So the app writes the verse into shared preferences whenever it changes, and
 * this class only ever reads. The consequence worth knowing: the widget shows
 * whatever the app last stored, so a device that has not opened the app since
 * midnight shows yesterday's verse until it does. That is the honest trade
 * against the alternative, which is a widget that is blank until something
 * launches the app.
 *
 * A first-run widget has nothing stored at all, which is why every field has a
 * fallback and none of them is an empty string.
 */
class TodaysShlokaWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.widget_todays_shloka).apply {

                val title = widgetData.getString(KEY_TITLE, null)
                val sanskrit = widgetData.getString(KEY_SANSKRIT, null)
                val meaning = widgetData.getString(KEY_MEANING, null)
                val contentId = widgetData.getString(KEY_CONTENT_ID, null)

                setTextViewText(
                    R.id.widget_title,
                    title ?: context.getString(R.string.widget_empty_title),
                )
                setTextViewText(
                    R.id.widget_sanskrit,
                    sanskrit ?: context.getString(R.string.widget_empty_sanskrit),
                )
                setTextViewText(
                    R.id.widget_meaning,
                    meaning ?: context.getString(R.string.widget_empty_meaning),
                )

                // Tapping opens the verse itself rather than the app's home
                // screen. A widget that shows a specific shloka and then opens
                // somewhere else is a widget that has wasted the tap.
                //
                // With nothing stored yet there is no verse to deep link to, so
                // the tap falls back to opening the app.
                // The *path* is a real in-app route, not just an identifier.
                //
                // This matters because Flutter does not hand the router the
                // same thing in both cases: a warm delivery passes the whole
                // URI, while a cold start reduces it to the path. An earlier
                // form of `vedamrita://shloka/<id>` therefore worked when the
                // app was already open and landed on "Page not found" when it
                // was not — which is the case a widget tap almost always is.
                //
                // Making the path itself `/home/shloka/<id>` removes the
                // difference: it resolves either way, with or without the
                // scheme surviving.
                val uri = if (contentId != null) {
                    android.net.Uri.parse("vedamrita://open/home/shloka/$contentId")
                } else {
                    null
                }

                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(
                        context,
                        MainActivity::class.java,
                        uri,
                    ),
                )
            }

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private companion object {
        /** Keys written by `WidgetService` on the Dart side. */
        const val KEY_TITLE = "widget_title"
        const val KEY_SANSKRIT = "widget_sanskrit"
        const val KEY_MEANING = "widget_meaning"
        const val KEY_CONTENT_ID = "widget_content_id"
    }
}
