package top.qvtek.lichta_widget

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar
import java.util.GregorianCalendar

/** Cỡ widget theo dp. */
internal data class WidgetSize(val width: Int, val height: Int)

/** Dựng hình widget cho ngày [today]. */
internal class WidgetViews(
    private val context: Context,
    private val data: WidgetData?,
    private val today: Calendar,
    private val size: WidgetSize,
) {
    fun month() = root { data, palette -> month(data, palette) }

    fun today() = root { data, palette -> today(data, palette) }

    /** Theo máy thì dựng cả bản sáng lẫn tối, launcher tự chọn bản để hiện. */
    private fun root(build: (WidgetData, Palette) -> RemoteViews): RemoteViews {
        val root = layout(R.layout.lichta_widget_root)
        val data =
            data ?: return root.apply {
                setViewVisibility(R.id.light, View.VISIBLE)
                setViewVisibility(R.id.dark, View.GONE)
                fill(R.id.light, message(context.getString(R.string.lichta_widget_open), null))
            }
        val content = { palette: Palette ->
            // Lâu quá không mở app thì hết ngày soạn sẵn.
            if (data.day(today) == null) message(data.stale, palette) else build(data, palette)
        }
        if (data.brightness == "system") {
            root.fill(R.id.light, content(data.light))
            root.fill(R.id.dark, content(data.dark))
        } else {
            root.setViewVisibility(R.id.light, View.VISIBLE)
            root.setViewVisibility(R.id.dark, View.GONE)
            root.fill(
                R.id.light,
                content(if (data.brightness == "dark") data.dark else data.light),
            )
        }
        return root
    }

    private fun message(text: String, palette: Palette?) =
        layout(R.layout.lichta_widget_message).apply {
            tint(R.id.panel, palette?.get("background") ?: 0xFFEDE2CD.toInt())
            setTextViewText(R.id.title, text)
            setTextColor(R.id.title, palette?.get("text") ?: 0xFF2A1D16.toInt())
            setOnClickPendingIntent(R.id.content, open(today))
        }

    private fun month(data: WidgetData, palette: Palette): RemoteViews {
        val first = GregorianCalendar(today.get(Calendar.YEAR), today.get(Calendar.MONTH), 1)
        val lead = (first.isoWeekday() - data.weekStart + 7) % 7
        val length = first.getActualMaximum(Calendar.DAY_OF_MONTH)
        val weeks = (lead + length + 6) / 7
        val row = (size.height - 64f) / weeks
        val view = layout(R.layout.lichta_widget_month)
        view.tint(R.id.panel, palette["background"])
        view.text(R.id.title, data.monthTitle(today).orEmpty(), palette["text"], 16f)
        view.text(
            R.id.lunar,
            data.day(today)!!.lunar,
            palette["accent"],
            12f,
        )
        if (size.width < 230) view.setViewVisibility(R.id.lunar, View.GONE)
        view.setOnClickPendingIntent(R.id.content, open(today))
        for (i in 0 until 7) {
            val weekday = (data.weekStart - 1 + i) % 7 + 1
            view.addView(
                R.id.weekdays,
                layout(R.layout.lichta_widget_weekday).apply {
                    text(
                        R.id.title,
                        data.weekdays[weekday - 1],
                        palette[if (weekday == 7) "sunday" else "muted"],
                        11f,
                    )
                },
            )
        }
        for (week in 0 until weeks) {
            val line = layout(R.layout.lichta_widget_week)
            for (i in 0 until 7) {
                val offset = week * 7 + i - lead
                line.addView(
                    R.id.week,
                    cell(data, palette, first.plusDays(offset), offset in 0 until length, row),
                )
            }
            view.addView(R.id.weeks, line)
        }
        return view
    }

    private fun cell(
        data: WidgetData,
        palette: Palette,
        day: Calendar,
        inMonth: Boolean,
        height: Float,
    ): RemoteViews {
        val view = layout(R.layout.lichta_widget_day)
        val info = data.day(day)
        val isToday = day.iso() == today.iso()
        val isRed = info?.isRed ?: (day.isoWeekday() == 7)
        fun color(name: String) = if (inMonth) palette[name] else palette[name].faded()
        view.text(
            R.id.number,
            "${day.get(Calendar.DAY_OF_MONTH)}",
            if (isToday) palette["onButton"] else color(if (isRed) "sunday" else "text"),
            (height * 0.4f).coerceIn(11f, 18f),
        )
        view.text(
            R.id.lunar,
            info?.lunarCell.orEmpty(),
            when {
                isToday -> palette["onButton"]
                info?.isLunarMark == true -> color("lunarMark")
                else -> color("muted")
            },
            (height * 0.27f).coerceIn(8f, 12f),
        )
        if (isToday) {
            view.setViewVisibility(R.id.today, View.VISIBLE)
            view.tint(R.id.today, palette["button"])
        }
        // Ô thấp thì bỏ chấm để số không bị cắt.
        if (height < 30) view.setViewVisibility(R.id.dots, View.GONE)
        val kinds = info?.items.orEmpty().map { it.kind }.distinct()
        for ((dot, kind) in listOf(R.id.dot1, R.id.dot2, R.id.dot3).zip(kinds)) {
            view.setViewVisibility(dot, View.VISIBLE)
            view.tint(dot, if (isToday) palette["onButton"] else color(kind))
        }
        view.setContentDescription(R.id.day, info?.label ?: day.iso())
        view.setOnClickPendingIntent(R.id.day, open(day))
        return view
    }

    private fun today(data: WidgetData, palette: Palette): RemoteViews {
        val info = data.day(today)!!
        val view = layout(R.layout.lichta_widget_today)
        view.tint(R.id.panel, palette["background"])
        view.tint(R.id.sheet, palette["card"])
        view.tint(R.id.head, palette["button"])
        // Phần còn lại của tờ lịch sau dải tháng và lề.
        val room = size.height - 36f
        view.text(R.id.title, data.monthTitle(today).orEmpty(), palette["onButton"], 11f)
        view.text(
            R.id.number,
            "${today.get(Calendar.DAY_OF_MONTH)}",
            palette[if (info.isRed) "sunday" else "text"],
            (room * 0.42f).coerceIn(26f, 84f),
        )
        view.text(R.id.weekday, info.weekday, palette["text"], (room * 0.12f).coerceIn(10f, 16f))
        view.text(R.id.lunar, info.lunar, palette["lunarMark"], (room * 0.11f).coerceIn(10f, 15f))
        view.text(R.id.canchi, info.canChi, palette["muted"], (room * 0.09f).coerceIn(9f, 12f))
        if (room < 96) view.setViewVisibility(R.id.canchi, View.GONE)
        view.setContentDescription(R.id.content, info.label)
        view.setOnClickPendingIntent(R.id.content, open(today))
        if (size.width < 210) {
            view.setViewVisibility(R.id.list, View.GONE)
        } else {
            view.setOnClickPendingIntent(R.id.list, open(today))
            list(view, data, palette)
        }
        return view
    }

    /** Việc hôm nay, còn chỗ thì thêm các ngày kế tiếp. */
    private fun list(view: RemoteViews, data: WidgetData, palette: Palette) {
        var left = ((size.height - 16) / 22).coerceAtLeast(2)
        for (offset in 0..DAYS_AHEAD) {
            val day = today.plusDays(offset)
            val info = data.day(day) ?: break
            if (info.items.isEmpty() && offset > 0) continue
            // Tên ngày mà không có mục nào bên dưới thì thừa.
            if (left < 2) break
            view.addView(
                R.id.list,
                layout(R.layout.lichta_widget_heading).apply {
                    text(
                        R.id.title,
                        when (offset) {
                            0 -> data.today
                            1 -> data.tomorrow
                            else -> info.heading
                        },
                        palette[if (offset == 0) "accent" else "muted"],
                        12f,
                    )
                },
            )
            left--
            if (info.items.isEmpty()) {
                view.addView(
                    R.id.list,
                    layout(R.layout.lichta_widget_heading).apply {
                        text(R.id.title, data.empty, palette["muted"], 13f)
                    },
                )
                left--
            }
            for (item in info.items.take(left)) {
                view.addView(R.id.list, item(item, palette, day))
                left--
            }
        }
    }

    private fun item(item: ItemData, palette: Palette, day: Calendar) =
        layout(R.layout.lichta_widget_item).apply {
            tint(R.id.bar, palette[item.kind])
            text(R.id.time, item.time, palette["muted"], 12f)
            if (item.time.isEmpty()) setViewVisibility(R.id.time, View.GONE)
            text(R.id.title, item.title, palette["text"], 13f)
            setOnClickPendingIntent(R.id.item, open(day))
        }

    private fun layout(id: Int) = RemoteViews(context.packageName, id)

    /** Mở app ở đúng ngày [day]. */
    private fun open(day: Calendar): PendingIntent {
        val intent =
            Intent()
                .setClassName(context.packageName, "${context.packageName}.MainActivity")
                // Mỗi ngày một action để các PendingIntent không đè lên nhau.
                .setAction("$OPEN_DAY.${day.iso()}")
                .putExtra(OPEN_DAY, day.iso())
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    companion object {
        const val OPEN_DAY = "top.qvtek.lichta.OPEN_DAY"
        private const val DAYS_AHEAD = 30
    }
}

private fun RemoteViews.fill(id: Int, content: RemoteViews) {
    removeAllViews(id)
    addView(id, content)
}

private fun RemoteViews.text(id: Int, text: String, color: Int, size: Float) {
    setTextViewText(id, text)
    setTextColor(id, color)
    // Ô trên widget cao cố định nên chữ không theo cỡ chữ của máy.
    setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_DIP, size)
}

/**
 * Tô hình trắng có sẵn thành màu [color]. Bộ lọc màu chỉ phủ lên nền trắng chứ
 * không làm hình trong đi, nên độ trong phải đặt riêng.
 */
private fun RemoteViews.tint(id: Int, color: Int) {
    setInt(id, "setColorFilter", color or (0xFF shl 24))
    setInt(id, "setImageAlpha", color ushr 24)
}

private fun Int.faded(): Int = (this and 0xFFFFFF) or ((this ushr 24) * 2 / 5 shl 24)

/** 1 là thứ Hai, 7 là Chủ Nhật. */
private fun Calendar.isoWeekday(): Int = (get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1
