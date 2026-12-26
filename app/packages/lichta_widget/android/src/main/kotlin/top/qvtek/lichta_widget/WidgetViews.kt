package top.qvtek.lichta_widget

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar
import kotlin.math.min
import kotlin.math.sqrt

/** Cỡ widget theo dp. */
internal data class WidgetSize(val width: Int, val height: Int)

/** Dựng widget cho ngày [today]: hình vẽ sẵn, bên trên là các ô bấm trong suốt. */
internal class WidgetViews(
    private val context: Context,
    private val data: WidgetData?,
    private val today: Calendar,
    /** Cỡ lúc cầm dọc, rồi tới lúc xoay ngang nếu khác. */
    private val sizes: List<WidgetSize>,
) {
    private val fonts by lazy { Fonts(context) }
    private val screen = context.resources.displayMetrics

    fun month() = views { face, scale -> month(face, scale) }

    fun today() = views { face, scale -> today(face, scale) }

    private fun views(build: (WidgetFace, Float) -> RemoteViews): RemoteViews {
        val portrait = root(sizes.first(), build)
        return if (sizes.size < 2) portrait else RemoteViews(root(sizes[1], build), portrait)
    }

    /** Theo máy thì dựng cả bản sáng lẫn tối, launcher tự chọn bản để hiện. */
    private fun root(size: WidgetSize, build: (WidgetFace, Float) -> RemoteViews): RemoteViews {
        val root = layout(R.layout.lichta_widget_root)
        val single = { content: RemoteViews ->
            root.setViewVisibility(R.id.light, View.VISIBLE)
            root.setViewVisibility(R.id.dark, View.GONE)
            root.fill(R.id.light, content)
        }
        val data = data
        if (data == null) {
            single(message(context.getString(R.string.lichta_widget_open), null))
            return root
        }
        val content = { palette: Palette ->
            // Lâu quá không mở app thì hết ngày soạn sẵn.
            if (data.day(today) == null) {
                message(data.stale, palette)
            } else {
                build(WidgetFace(data, palette, today, size, fonts, corner()), scale())
            }
        }
        when (data.brightness) {
            "system" -> {
                root.fill(R.id.light, content(data.light))
                root.fill(R.id.dark, content(data.dark))
            }
            "dark" -> single(content(data.dark))
            else -> single(content(data.light))
        }
        return root
    }

    /**
     * Số điểm ảnh cho mỗi dp. Android bỏ widget khi tổng số hình quá 1,5 lần màn
     * hình, nên widget to thì vẽ thưa bớt.
     */
    private fun scale(): Float {
        val copies = if (data?.brightness == "system") 2 else 1
        val area = sizes.sumOf { it.width * it.height } * copies
        val room = 1.1f * screen.widthPixels * screen.heightPixels
        return min(screen.density, sqrt(room / area))
    }

    /** Bo góc theo máy, để viền không bị launcher cắt mất. */
    private fun corner(): Float {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return 22f
        val radius =
            context.resources.getDimension(android.R.dimen.system_app_widget_background_radius)
        return (radius / screen.density).coerceIn(12f, 28f)
    }

    private fun message(text: String, palette: Palette?) =
        layout(R.layout.lichta_widget_message).apply {
            val color = palette?.get("panel") ?: 0xFFEDE2CD.toInt()
            setInt(R.id.panel, "setColorFilter", color)
            setTextViewText(R.id.title, text)
            setTextColor(R.id.title, palette?.get("text") ?: 0xFF2A1D16.toInt())
            setOnClickPendingIntent(R.id.content, open(today))
        }

    private fun month(face: WidgetFace, scale: Float): RemoteViews {
        val view = layout(R.layout.lichta_widget_face)
        view.setImageViewBitmap(R.id.face, face.drawMonth(scale))
        view.target(R.id.content, today, data!!.day(today)!!.label)
        val grid = face.grid
        view.pad(R.id.rows, grid.left, grid.top, grid.left, face.gridBottom)
        val days = MonthDays(today, data.weekStart)
        for (week in 0 until days.weeks) {
            val line = layout(R.layout.lichta_widget_row)
            for (i in 0 until 7) {
                val day = days.day(week, i)
                val cell = layout(R.layout.lichta_widget_cell)
                cell.target(R.id.cell, day, data.day(day)?.label ?: day.iso())
                line.addView(R.id.row, cell)
            }
            view.addView(R.id.rows, line)
        }
        return view
    }

    private fun today(face: WidgetFace, scale: Float): RemoteViews {
        val view = layout(R.layout.lichta_widget_face)
        view.setImageViewBitmap(R.id.face, face.drawToday(scale))
        view.target(R.id.content, today, data!!.day(today)!!.label)
        val top = face.rowsTop
        view.pad(R.id.rows, face.listLeft, top, 10f, face.rowsBottom)
        for (row in face.rows) {
            val line = layout(R.layout.lichta_widget_row)
            val cell = layout(R.layout.lichta_widget_cell)
            val label = "${row.info.label}. ${row.item.title}, ${row.item.note}"
            cell.target(R.id.cell, row.day, label)
            line.addView(R.id.row, cell)
            view.addView(R.id.rows, line)
        }
        return view
    }

    private fun RemoteViews.target(id: Int, day: Calendar, label: String) {
        setContentDescription(id, label)
        setOnClickPendingIntent(id, open(day))
    }

    private fun RemoteViews.pad(id: Int, left: Float, top: Float, right: Float, bottom: Float) {
        fun px(dp: Float) = (dp * screen.density).toInt()
        setViewPadding(id, px(left), px(top), px(right), px(bottom))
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
    }
}

private fun RemoteViews.fill(id: Int, content: RemoteViews) {
    removeAllViews(id)
    addView(id, content)
}
