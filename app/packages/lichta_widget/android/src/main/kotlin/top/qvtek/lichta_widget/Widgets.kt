package top.qvtek.lichta_widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.widget.RemoteViews
import java.util.Calendar
import java.util.GregorianCalendar

class TodayWidget : LichtaWidgetProvider() {
    override fun build(views: WidgetViews) = views.today()
}

class MonthWidget : LichtaWidgetProvider() {
    override fun build(views: WidgetViews) = views.month()
}

abstract class LichtaWidgetProvider : AppWidgetProvider() {
    internal abstract fun build(views: WidgetViews): RemoteViews

    // Android gọi khi vừa đặt widget, sau khi khởi động máy và cập nhật app.
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val data = WidgetData.load(context)
        for (id in ids) draw(context, manager, id, data)
        scheduleMidnight(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) = draw(context, manager, id, WidgetData.load(context))

    internal fun draw(context: Context, manager: AppWidgetManager, id: Int, data: WidgetData?) {
        val options = manager.getAppWidgetOptions(id)
        // Launcher chưa báo cỡ thì lấy cỡ mặc định.
        fun size(name: String, fallback: Int) = options.getInt(name).takeIf { it > 0 } ?: fallback
        val tall = if (this is MonthWidget) 300 else 150
        val portrait =
            WidgetSize(
                size(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 300),
                size(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, tall),
            )
        val landscape =
            WidgetSize(
                size(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, portrait.width),
                size(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, portrait.height),
            )
        val views = WidgetViews(context, data, GregorianCalendar(), listOf(portrait, landscape).distinct())
        manager.updateAppWidget(id, build(views))
    }
}

/** Vẽ lại khi sang ngày mới, đổi giờ hoặc vừa cập nhật app. */
class RefreshReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = refreshAll(context)
}

/** Vẽ lại mọi widget đang đặt; chưa đặt cái nào thì thôi. */
internal fun refreshAll(context: Context) {
    val manager = AppWidgetManager.getInstance(context) ?: return
    for (provider in listOf(TodayWidget(), MonthWidget())) {
        val ids = manager.getAppWidgetIds(ComponentName(context, provider.javaClass))
        if (ids.isNotEmpty()) provider.onUpdate(context, manager, ids)
    }
}

/**
 * Hẹn vẽ lại lúc 0 giờ. Không đánh thức máy: đang tắt màn hình thì đợi tới lúc
 * bật lên mới chạy.
 */
private fun scheduleMidnight(context: Context) {
    val alarms = context.getSystemService(AlarmManager::class.java) ?: return
    val midnight =
        GregorianCalendar().apply {
            add(Calendar.DAY_OF_MONTH, 1)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 1)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
    val refresh =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, RefreshReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
        alarms.setExact(AlarmManager.RTC, midnight, refresh)
    } else {
        alarms.set(AlarmManager.RTC, midnight, refresh)
    }
}
