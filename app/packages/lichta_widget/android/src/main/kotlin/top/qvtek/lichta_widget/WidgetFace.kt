package top.qvtek.lichta_widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.DashPathEffect
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.text.TextPaint
import android.text.TextUtils
import java.util.Calendar
import java.util.GregorianCalendar
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min

/** Phông chữ của app, để widget nhìn cùng kiểu với app. */
internal class Fonts(context: Context) {
    private val assets = context.assets

    val regular = load("BeVietnamPro-Regular", Typeface.DEFAULT)
    val semiBold = load("BeVietnamPro-SemiBold", Typeface.DEFAULT_BOLD)
    val bold = load("BeVietnamPro-Bold", Typeface.DEFAULT_BOLD)

    /** Số kiểu lịch treo tường, chỉ có 0 đến 9. */
    val calendar = load("LichTaSo", Typeface.create(Typeface.SERIF, Typeface.BOLD))

    /** Phông đang dùng của điện thoại, cho tờ lịch bên trái của widget Hôm nay. */
    val phone: Typeface = Typeface.DEFAULT
    val phoneBold: Typeface = Typeface.DEFAULT_BOLD

    private fun load(name: String, fallback: Typeface) =
        runCatching { Typeface.createFromAsset(assets, "flutter_assets/fonts/$name.ttf") }
            .getOrDefault(fallback)
}

/** Các ngày trong lưới tháng của [today]. */
internal class MonthDays(today: Calendar, weekStart: Int) {
    private val first =
        GregorianCalendar(today.get(Calendar.YEAR), today.get(Calendar.MONTH), 1)
    private val lead = (first.isoWeekday() - weekStart + 7) % 7
    private val length = first.getActualMaximum(Calendar.DAY_OF_MONTH)

    val weeks = (lead + length + 6) / 7

    fun day(week: Int, column: Int): Calendar = first.plusDays(week * 7 + column - lead)

    fun isInMonth(week: Int, column: Int) = week * 7 + column - lead in 0 until length
}

/** Một dòng trong danh sách việc của widget Hôm nay. */
internal class ListRow(val day: Calendar, val info: DayData, val item: ItemData, val first: Boolean)

/**
 * Vẽ mặt widget thành hình, mỗi giao diện một dáng riêng như trong app.
 *
 * Launcher không cho widget dùng phông riêng, trăng khuyết hay nền loang, nên
 * vẽ thành hình rồi đặt các ô bấm trong suốt lên trên, xem [WidgetViews].
 * Mọi số đo tính bằng dp.
 */
internal class WidgetFace(
    private val data: WidgetData,
    private val colors: Palette,
    private val today: Calendar,
    private val size: WidgetSize,
    private val fonts: Fonts,
    private val corner: Float,
) {
    private val width = size.width.toFloat()
    private val height = size.height.toFloat()
    private val whole = RectF(0f, 0f, width, height)
    private val info = data.day(today)!!
    private val look = data.look
    private val number = "${today.get(Calendar.DAY_OF_MONTH)}"
    private val line = colors["muted"].withAlpha(0.25f)
    private lateinit var canvas: Canvas

    fun drawMonth(scale: Float) = draw(scale) { month() }

    fun drawToday(scale: Float) = draw(scale) { today() }

    private fun draw(scale: Float, paint: () -> Unit): Bitmap {
        val bitmap =
            Bitmap.createBitmap(
                max(1, (width * scale).toInt()),
                max(1, (height * scale).toInt()),
                Bitmap.Config.ARGB_8888,
            )
        canvas = Canvas(bitmap)
        canvas.scale(bitmap.width / width, bitmap.height / height)
        background()
        canvas.save()
        canvas.clipPath(Path().apply { addRoundRect(whole, corner, corner, Path.Direction.CW) })
        paint()
        canvas.restore()
        if (look == GLASS) rim(whole, corner)
        return bitmap
    }

    // Nền.

    private fun background() {
        val paint = fill(colors["panel"])
        val sky = colors.sky
        if (sky.isNotEmpty()) {
            paint.shader =
                LinearGradient(0f, 0f, width * 0.25f, height, sky, null, Shader.TileMode.CLAMP)
        }
        if (look != GLASS) {
            canvas.drawRoundRect(whole, corner, corner, paint)
            return
        }
        // Launcher không cho làm mờ hình nền phía sau, nên kính lấy màu loang
        // của app và chỉ hơi trong để chữ vẫn rõ.
        paint.color = colors["panel"]
        canvas.drawRoundRect(whole, corner, corner, paint)
        for (glow in colors.glows) {
            val radius = glow.radius * max(width, height) * 0.62f
            paint.color = OPAQUE
            paint.shader =
                RadialGradient(
                    width * (glow.x + 1) / 2,
                    height * (glow.y + 1) / 2,
                    radius,
                    glow.color.withAlpha(0.8f),
                    glow.color.withAlpha(0f),
                    Shader.TileMode.CLAMP,
                )
            canvas.drawRoundRect(whole, corner, corner, paint)
        }
    }

    /** Viền sáng của kính: ánh sáng hắt từ góc trên trái và dưới phải. */
    private fun rim(box: RectF, radius: Float) {
        val shine = colors["shine"]
        val alpha = (shine ushr 24) / 255f
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 1.2f
        paint.shader =
            LinearGradient(
                box.left,
                box.top,
                box.right,
                box.bottom,
                intArrayOf(
                    shine,
                    shine.withAlpha(alpha * 0.25f),
                    shine.withAlpha(alpha * 0.25f),
                    shine.withAlpha(alpha * 0.8f),
                ),
                floatArrayOf(0f, 0.35f, 0.65f, 1f),
                Shader.TileMode.CLAMP,
            )
        val line = RectF(box).apply { inset(0.6f, 0.6f) }
        canvas.drawRoundRect(line, radius - 0.6f, radius - 0.6f, paint)
    }

    /** Tấm kính nhỏ nằm trên nền. */
    private fun pane(box: RectF, radius: Float) {
        canvas.drawRoundRect(box, radius, radius, fill(colors["card"]))
        rim(box, radius)
    }

    /** Vài ngôi sao trong [box], chỗ nào cũng như chỗ nào ở mọi lần vẽ. */
    private fun stars(box: RectF, count: Int) {
        var seed = 7
        fun next(): Float {
            seed = (seed * 73 + 41) % 997
            return seed / 997f
        }
        repeat(count) {
            val paint = fill(WHITE.withAlpha(0.3f + next() * 0.6f))
            canvas.drawCircle(
                box.left + next() * box.width(),
                box.top + next() * box.height(),
                0.4f + next() * 0.8f,
                paint,
            )
        }
    }

    /** Mặt trăng của ngày âm [day], tròn khuyết giống trong app. */
    private fun moon(x: Float, y: Float, r: Float, day: Int) {
        val lit = colors["moon"]
        val glow = fill(OPAQUE)
        glow.shader =
            RadialGradient(
                x,
                y,
                r * 1.35f,
                intArrayOf(lit.withAlpha(0.55f), lit.withAlpha(0.55f), lit.withAlpha(0f)),
                floatArrayOf(0f, 0.7f, 1f),
                Shader.TileMode.CLAMP,
            )
        canvas.drawCircle(x, y, r * 1.35f, glow)
        // Phần khuất lấy màu trời để vầng sáng không lấp mất.
        canvas.drawCircle(x, y, r, fill(colors.sky.first()))
        canvas.drawCircle(x, y, r, fill(colors["muted"].withAlpha(0.35f)))
        val phase = ((day - 1) / 29.53f).coerceIn(0f, 1f)
        val k = cos(2 * PI * phase).toFloat()
        val disc = RectF(x - r, y - r, x + r, y + r)
        // Trăng non sáng bên phải, trăng già sáng bên trái.
        val shape =
            Path().apply {
                addArc(disc, if (phase < 0.5f) -90f else 90f, 180f)
                close()
            }
        val middle =
            Path().apply {
                addOval(RectF(x - r * abs(k), y - r, x + r * abs(k), y + r), Path.Direction.CW)
            }
        shape.op(middle, if (k > 0) Path.Op.DIFFERENCE else Path.Op.UNION)
        canvas.drawPath(shape, fill(lit))
        canvas.save()
        canvas.clipPath(shape)
        val crater = fill(0x12000000)
        canvas.drawCircle(x - r * 0.32f, y - r * 0.22f, r * 0.21f, crater)
        canvas.drawCircle(x + r * 0.3f, y + r * 0.32f, r * 0.29f, crater)
        canvas.drawCircle(x + r * 0.34f, y - r * 0.45f, r * 0.13f, crater)
        canvas.restore()
    }

    // Lịch tháng.

    /** Chỗ của lưới ngày, để đặt ô bấm khớp với hình. */
    val grid: RectF by lazy {
        val top =
            when {
                isShort -> 48f
                look == BLOC -> 82f
                look == MOON -> 80f
                look == GLASS -> 74f
                else -> 62f
            }
        val side = if (look == GLASS) 12f else 8f
        RectF(side, top, width - side, height - if (look == GLASS) 12f else 8f)
    }

    val gridBottom get() = height - grid.bottom

    private val isShort get() = height < 240

    private fun month() {
        val title = 18f.coerceAtMost(width / 14)
        val half = width / 2
        when (look) {
            BLOC -> {
                val head = if (isShort) 30f else 58f
                canvas.drawRect(0f, 0f, width, head, fill(colors["today"]))
                val name = info.month
                val year = "${today.get(Calendar.YEAR)}"
                if (isShort) {
                    text(name, 14f, 20f, 14f, fonts.bold, PAPER, half)
                    text(year, width - 14, 21f, 17f, fonts.calendar, PAPER, half, END)
                } else {
                    for (x in listOf(0.34f, 0.66f)) {
                        canvas.drawCircle(width * x, 10f, 4.5f, fill(0x40000000))
                    }
                    text(
                        info.yearCanChi.uppercase(),
                        18f,
                        23f,
                        9f,
                        fonts.semiBold,
                        PAPER.withAlpha(0.85f),
                        half,
                        spacing = 0.08f,
                    )
                    text(name, 18f, 44f, 21f, fonts.bold, PAPER, half)
                    text(year, width - 18, 42f, 30f, fonts.calendar, PAPER, half, END)
                }
                dashes(0f, head, width, head, PAPER.withAlpha(0.45f))
            }
            CLEAN -> {
                val y = if (isShort) 22f else 32f
                val size = if (isShort) 14f else 19f
                text(info.month, 16f, y, size, fonts.bold, colors["text"], half)
                val x = 16 + measure(info.month, size, fonts.bold) + 6
                text(
                    "${today.get(Calendar.YEAR)}",
                    x,
                    y,
                    size,
                    fonts.regular,
                    colors["muted"],
                    half,
                )
                if (width >= WIDE) {
                    text(info.lunar, width - 16, y, 13f, fonts.semiBold, colors["accent"], half, END)
                }
            }
            MOON -> {
                if (isShort) {
                    text(info.monthTitle, 14f, 22f, 14f, fonts.bold, colors["text"], width - 56)
                    moon(width - 24, 17f, 10f, info.lunarDay)
                } else {
                    if (width >= 300) stars(RectF(width * 0.6f, 6f, width - 78, 54f), 18)
                    text(info.monthTitle, 18f, 33f, title, fonts.bold, colors["text"], width - 100)
                    text(
                        info.lunar,
                        18f,
                        51f,
                        13f,
                        fonts.semiBold,
                        colors["accent"],
                        width - 100,
                    )
                    moon(width - 43, 36f, 22f, info.lunarDay)
                }
            }
            GLASS -> {
                val y = if (isShort) 21f else 34f
                val size = if (isShort) 14f else title
                text(info.monthTitle, 18f, y, size, fonts.bold, colors["text"], width - 40)
                if (width >= 290 && !isShort) {
                    val label = measure(info.lunar, 12f, fonts.semiBold)
                    val pill = RectF(width - 40 - label, 15f, width - 16, 41f)
                    pane(pill, 13f)
                    text(info.lunar, pill.left + 12, 32.5f, 12f, fonts.semiBold, colors["text"], 120f)
                }
                val top = grid.top - if (isShort) 18 else 24
                pane(RectF(8f, top, width - 8, height - 8), max(corner - 8, 10f))
            }
        }
        val column = grid.width() / 7
        for (i in 0 until 7) {
            val weekday = (data.weekStart - 1 + i) % 7 + 1
            text(
                data.weekdays[weekday - 1],
                grid.left + column * (i + 0.5f),
                grid.top - 7,
                if (isShort) 9.5f else 11f,
                fonts.bold,
                colors[if (weekday == 7) "sunday" else "muted"],
                column,
                CENTER,
            )
        }
        val days = MonthDays(today, data.weekStart)
        val row = grid.height() / days.weeks
        for (week in 0 until days.weeks) {
            val y = grid.top + row * week
            if (look == CLEAN && week > 0) {
                canvas.drawRect(grid.left, y - 0.4f, grid.right, y + 0.4f, fill(line))
            }
            for (i in 0 until 7) {
                val x = grid.left + column * i
                cell(RectF(x, y, x + column, y + row), days.day(week, i), days.isInMonth(week, i))
            }
        }
    }

    private fun cell(box: RectF, day: Calendar, inMonth: Boolean) {
        val info = data.day(day)
        val isToday = day.iso() == today.iso()
        val items = info?.items.orEmpty()
        val row = box.height()
        val x = box.centerX()
        // Kiểu gọn rõ còn phải chừa chỗ cho tên việc.
        val tight = look == CLEAN
        val numberSize = (row * if (tight) 0.3f else 0.34f).coerceIn(10.5f, 17f)
        val lunarSize = (row * if (tight) 0.19f else 0.23f).coerceIn(8f, 11.5f)
        val texts = numberSize * 1.22f + lunarSize * 1.2f
        val names = look == CLEAN && row - texts >= 14
        val dots = !names && row - texts >= 7
        val fillsCell = isToday && (look == MOON || look == GLASS)
        fun color(name: String) = colors[name].let { if (inMonth) it else it.faded() }

        val top =
            if (names) box.top + 1.5f else box.centerY() - (texts + if (dots) 7 else 0) / 2
        if (fillsCell) {
            val room = min(box.width() / 2 - 1.5f, 24f)
            val mark =
                RectF(
                    x - room,
                    max(box.top + 0.5f, top - 4),
                    x + room,
                    min(box.bottom - 0.5f, top + texts + if (dots) 10 else 3),
                )
            val radius = min(14f, mark.height() / 3)
            canvas.drawRoundRect(mark, radius, radius, fill(colors["today"]))
            if (look == GLASS) rim(mark, radius)
        } else if (isToday) {
            val half = max(numberSize * 0.95f, 12f).coerceAtMost(box.width() / 2)
            val mark = RectF(x - half, top - 1, x + half, top + numberSize * 1.22f)
            val radius = if (look == BLOC) 6f else mark.height() / 2
            canvas.drawRoundRect(mark, radius, radius, fill(colors["today"]))
        }
        val isRed = info?.isRed ?: (day.isoWeekday() == 7)
        text(
            "${day.get(Calendar.DAY_OF_MONTH)}",
            x,
            top + numberSize * 0.95f,
            numberSize,
            fonts.bold,
            if (isToday) colors["onToday"] else color(if (isRed) "sunday" else "text"),
            box.width(),
            CENTER,
        )
        val isMark = info?.isLunarMark == true
        val lunar = info?.lunarCell.orEmpty()
        val lunarFont = if (isMark) fonts.bold else fonts.regular
        val base = top + numberSize * 1.22f + lunarSize * 0.98f
        // Đêm rằm có mặt trăng nhỏ đứng trước.
        val full = look == MOON && info?.lunarDay == 15 && row >= 34
        text(
            lunar,
            if (full) x + 5 else x,
            base,
            lunarSize,
            lunarFont,
            when {
                fillsCell -> colors["onToday"]
                isMark -> color("lunarMark")
                else -> color("muted")
            },
            box.width(),
            CENTER,
        )
        if (full) {
            val left = x + 5 - measure(lunar, lunarSize, lunarFont) / 2
            val disc = fill(color("moon"))
            canvas.drawCircle(left - 6, base - lunarSize * 0.36f, 3.6f, disc)
            disc.style = Paint.Style.STROKE
            disc.strokeWidth = 0.7f
            disc.color = color("lunarMark")
            canvas.drawCircle(left - 6, base - lunarSize * 0.36f, 3.6f, disc)
        }
        val below = top + texts + 1.5f
        if (names) {
            names(items, box, below, inMonth)
        } else if (dots) {
            val kinds = items.map { it.kind }.distinct().take(3)
            var dot = x - (kinds.size - 1) * 3f
            for (kind in kinds) {
                val paint = fill(if (fillsCell) colors["onToday"] else color(kind))
                canvas.drawCircle(dot, below + 2, 2f, paint)
                dot += 6
            }
        }
    }

    /** Tên việc nằm ngay trong ô ngày; nhiều quá thì ghi số còn lại. */
    private fun names(items: List<ItemData>, box: RectF, top: Float, inMonth: Boolean) {
        val step = 11f
        val room = ((box.bottom - top) / step).toInt().coerceAtLeast(1)
        val shown = if (items.size <= room) items.size else max(1, room - 1)
        var y = top
        for (item in items.take(shown)) {
            val chip = RectF(box.left + 1.5f, y, box.right - 1.5f, y + step - 1)
            val color = colors[item.kind]
            canvas.drawRoundRect(chip, 3f, 3f, fill(if (inMonth) color else color.faded()))
            canvas.save()
            canvas.clipRect(chip)
            // Ô hẹp, cắt ngang chữ còn đọc được nhiều hơn là chừa chỗ cho dấu ba chấm.
            text(
                item.title,
                chip.left + 2.5f,
                y + 7.8f,
                7.6f,
                fonts.semiBold,
                if (inMonth) WHITE else WHITE.faded(),
                Float.MAX_VALUE,
            )
            canvas.restore()
            y += step
        }
        if (shown < items.size && box.bottom - y >= 7) {
            text(
                "+${items.size - shown}",
                box.centerX(),
                y + 6.5f,
                8f,
                fonts.semiBold,
                colors["muted"],
                box.width(),
                CENTER,
            )
        }
    }

    // Hôm nay.

    /** Hẹp quá thì chỉ còn tờ lịch. */
    private val hasList = width >= 210

    /** Hai tờ đỏ và kem đặt cạnh nhau khi widget thấp mà đủ rộng. */
    private val sideBySide = look == BLOC && hasList && height < 200 && width >= 300

    /** Tờ lịch của hôm nay. */
    private val sheet: RectF =
        when {
            !hasList -> RectF(whole)
            sideBySide -> RectF(0f, 0f, 168f, height)
            else -> RectF(0f, 0f, (width * 0.32f).coerceIn(84f, 130f), height)
        }

    /** Chỗ của danh sách, null khi widget quá hẹp. */
    private val listArea: RectF? =
        if (hasList) RectF(sheet.right + 10, 10f, width - 10, height - 10) else null

    private val isFree = info.items.isEmpty()

    val rows: List<ListRow>
    val rowHeight: Float

    /** Mép trên của dòng đầu, để đặt ô bấm khớp với hình. */
    val rowsTop: Float
    val listLeft = listArea?.left ?: 0f

    /** Khoảng trống dưới dòng cuối. */
    val rowsBottom get() = height - rowsTop - rowHeight * rows.size

    init {
        val area = listArea
        if (area == null) {
            rows = emptyList()
            rowHeight = 0f
            rowsTop = 0f
        } else {
            val heading = if (isFree) HEADING else 0f
            val room = area.height() - heading
            val count = (room / MIN_ROW).toInt().coerceAtLeast(1)
            rows = collect(count)
            rowHeight = min(room / max(rows.size, 1), 48f)
            rowsTop = area.top + heading + (room - rowHeight * rows.size) / 2
        }
    }

    private fun collect(count: Int): List<ListRow> {
        val rows = mutableListOf<ListRow>()
        for (offset in 0..DAYS_AHEAD) {
            val day = today.plusDays(offset)
            val info = data.day(day) ?: break
            info.items.forEachIndexed { i, item -> rows += ListRow(day, info, item, i == 0) }
            if (rows.size >= count) break
        }
        return rows.take(count)
    }

    private fun today() {
        if (look == MOON && hasList) {
            // Chỉ rải ở dải trên cùng, để sao không chen vào chữ.
            stars(RectF(16f, 3f, width - 16, 9f), 16)
        }
        sheet()
        val area = listArea ?: return
        if (isFree) {
            val y = rowsTop - HEADING + 15
            text(data.today, area.left + 4, y, 12.5f, fonts.bold, colors["accent"], 120f)
            val x = area.left + 8 + measure(data.today, 12.5f, fonts.bold)
            text(data.free, x, y, 12.5f, fonts.regular, colors["muted"], area.right - x)
        }
        // Chỉ có việc hôm nay thì khỏi ghi ngày ở từng dòng.
        val dated = rows.any { it.day.iso() != today.iso() }
        rows.forEachIndexed { i, row ->
            val top = rowsTop + i * rowHeight
            row(row, RectF(area.left, top, area.right, top + rowHeight), dated, i == rows.lastIndex)
        }
    }

    private fun row(row: ListRow, box: RectF, dated: Boolean, last: Boolean) {
        val inner = RectF(box.left, box.top + 2.5f, box.right, box.bottom - 2.5f)
        val y = inner.centerY()
        var left = inner.left + 5
        if (look == GLASS) pane(inner, min(13f, inner.height() / 2))
        if (look == BLOC && !last) {
            val end = box.bottom
            canvas.drawRect(box.left, end - 0.4f, box.right, end + 0.4f, fill(line))
        }
        if (dated) {
            if (row.first) {
                val x = left + 14
                val weekday = row.day.isoWeekday()
                val isToday = row.day.iso() == today.iso()
                text(
                    data.weekdays[weekday - 1],
                    x,
                    y - 4.5f,
                    9f,
                    fonts.semiBold,
                    colors[if (isToday) "accent" else if (row.info.isRed) "sunday" else "muted"],
                    30f,
                    CENTER,
                )
                val date = row.day.get(Calendar.DAY_OF_MONTH)
                // Sang tháng khác thì ghi kèm tháng.
                val month = row.day.get(Calendar.MONTH)
                val name = if (month == today.get(Calendar.MONTH)) "$date" else "$date/${month + 1}"
                val size = if (name.length > 4) 10.5f else 13.5f
                val color = colors[if (isToday) "accent" else "text"]
                text(name, x, y + 9.5f, size, fonts.bold, color, 32f, CENTER)
            }
            left += 34
        }
        val color = colors[row.item.kind]
        val title: Int
        val note: Int
        if (look == CLEAN) {
            canvas.drawRoundRect(RectF(left, inner.top, inner.right, inner.bottom), 8f, 8f, fill(color))
            title = WHITE
            note = WHITE.withAlpha(0.92f)
            left += 8
        } else {
            val half = min(12f, inner.height() / 2 - 4)
            canvas.drawRoundRect(RectF(left, y - half, left + 3.5f, y + half), 2f, 2f, fill(color))
            title = colors["text"]
            note = colors["muted"]
            left += 10
        }
        val room = inner.right - 7 - left
        text(row.item.title, left, y - 1, 12.5f, fonts.semiBold, title, room)
        text(row.item.note, left, y + 11.5f, 10f, fonts.regular, note, room)
    }

    private fun sheet() {
        val tall = height >= 200
        // Chỗ thấp thì bớt can chi để số ngày còn to.
        val roomy = height >= 140
        val weekday = info.weekday
        val lunarMark = colors["lunarMark"]
        when (look) {
            BLOC -> {
                val red: RectF
                val paper: RectF?
                if (sideBySide) {
                    red = RectF(0f, 0f, 96f, height)
                    paper = RectF(96f, 0f, sheet.right, height)
                } else {
                    val cut = if (roomy) height * 0.56f else height * 0.74f
                    red = RectF(0f, 0f, sheet.right, cut)
                    paper = RectF(0f, cut, sheet.right, height)
                }
                canvas.drawRect(red, fill(colors["today"]))
                canvas.drawRect(paper, fill(PAPER))
                val month = info.month.uppercase()
                stack(
                    red,
                    listOfNotNull(
                        Line(weekday.uppercase(), 11.5f, fonts.phoneBold, PAPER, 5f, 0.08f),
                        Line(number, 66f, fonts.phoneBold, PAPER, 7f),
                        Line(month, 11.5f, fonts.phoneBold, PAPER, 0f, 0.08f).takeIf { roomy },
                    ),
                )
                stack(
                    paper,
                    if (roomy) {
                        listOfNotNull(
                            Line(data.lunarHeading.uppercase(), 11f, fonts.phoneBold, PAPER_MARK, 4f),
                            Line("${info.lunarDay}", 34f, fonts.phoneBold, PAPER_RED, 5f),
                            Line(info.lunarMonth, 11.5f, fonts.phoneBold, PAPER_TEXT, 2f),
                            Line(info.canChi, 10.5f, fonts.phone, PAPER_MUTED, 0f)
                                .takeIf { tall || sideBySide },
                        )
                    } else {
                        listOf(Line(info.lunar, 13f, fonts.phoneBold, PAPER_RED, 0f))
                    },
                )
                if (sideBySide) {
                    dashes(sheet.right, 0f, sheet.right, height, PAPER_MUTED.withAlpha(0.45f))
                }
            }
            CLEAN ->
                stack(
                    sheet,
                    listOfNotNull(
                        Line(weekday, 15f, fonts.phoneBold, colors["accent"], 6f),
                        Line(number, 58f, fonts.phoneBold, colors["text"], 8f),
                        Line(info.month, 13f, fonts.phone, colors["muted"], if (tall) 22f else 3f)
                            .takeIf { roomy },
                        Line(info.lunar, 14f, fonts.phoneBold, colors["accent"], 2f),
                        Line(info.canChi, 12f, fonts.phone, colors["muted"], 0f).takeIf { tall },
                    ),
                )
            MOON ->
                stack(
                    sheet,
                    listOfNotNull(
                        Line("", 84f, fonts.phoneBold, 0, 8f, moon = true),
                        Line(info.lunarTitle, 16f, fonts.phoneBold, colors["accent"], 2f),
                        Line(info.canChi, 12f, fonts.phone, colors["muted"], if (tall) 12f else 4f)
                            .takeIf { roomy },
                        Line(weekday, 14.5f, fonts.phoneBold, colors["text"], 1f).takeIf { tall },
                        Line(
                            "$number/${today.get(Calendar.MONTH) + 1}".let {
                                if (tall) "$number ${info.month.lowercase()}" else "$weekday, $it"
                            },
                            12f,
                            if (tall) fonts.phone else fonts.phoneBold,
                            colors["text"],
                            0f,
                        ),
                    ),
                )
            GLASS -> {
                val box =
                    if (hasList) {
                        RectF(10f, 10f, sheet.right, height - 10)
                    } else {
                        RectF(8f, 8f, width - 8, height - 8)
                    }
                pane(box, max(corner - 8, 10f))
                stack(
                    box,
                    listOfNotNull(
                        Line(weekday, 14.5f, fonts.phoneBold, colors["text"], 6f),
                        Line(number, 56f, fonts.phoneBold, colors["text"], 8f),
                        Line(info.month, 13f, fonts.phone, colors["muted"], if (tall) 14f else 4f)
                            .takeIf { roomy },
                        Line(info.lunar, 13f, fonts.phoneBold, lunarMark, if (tall) 11f else 2f, pill = tall),
                        Line(info.canChi, 11.5f, fonts.phone, colors["muted"], 0f).takeIf { tall },
                    ),
                )
            }
        }
    }

    // Chữ.

    /** Một dòng trong tờ lịch; [gap] là khoảng cách tới dòng dưới. */
    private class Line(
        val text: String,
        val size: Float,
        val font: Typeface,
        val color: Int,
        val gap: Float,
        val spacing: Float = 0f,
        val moon: Boolean = false,
        val pill: Boolean = false,
    )

    /** Xếp [lines] vào giữa [box], tự to nhỏ cho vừa. */
    private fun stack(box: RectF, lines: List<Line>) {
        // Số không có nét thò xuống nên đo đúng nét vẽ, chữ thì theo cỡ chữ.
        val isNumber = { line: Line -> line.text.isNotEmpty() && line.text.all { it.isDigit() } }
        val bounds =
            lines.map { line ->
                Rect().also {
                    if (isNumber(line)) {
                        paint(line.size, line.font, 0).getTextBounds(line.text, 0, line.text.length, it)
                    }
                }
            }
        val heights =
            lines.mapIndexed { i, line ->
                when {
                    line.moon -> line.size
                    isNumber(line) -> bounds[i].height().toFloat()
                    else -> line.size * 1.2f
                }
            }
        val total = heights.sum() + lines.dropLast(1).sumOf { it.gap.toDouble() }.toFloat()
        val widest =
            lines.maxOf {
                if (it.moon) it.size else measure(it.text, it.size, it.font, it.spacing) + if (it.pill) 18 else 0
            }
        val scale = min(1.3f, min((box.height() - 14) / total, (box.width() - 18) / widest))
        val x = box.centerX()
        var y = box.centerY() - total * scale / 2
        lines.forEachIndexed { i, line ->
            val h = heights[i] * scale
            val size = line.size * scale
            if (line.moon) {
                moon(x, y + h / 2, h / 2 * 0.86f, info.lunarDay)
            } else {
                if (line.pill) {
                    val half = measure(line.text, size, line.font) / 2 + 9 * scale
                    pane(RectF(x - half, y - 4 * scale, x + half, y + h + 4 * scale), h)
                }
                val base = if (isNumber(line)) y - bounds[i].top * scale else y + size * 0.96f
                text(line.text, x, base, size, line.font, line.color, box.width(), CENTER, line.spacing)
            }
            y += h + line.gap * scale
        }
    }

    private fun paint(size: Float, font: Typeface, color: Int, spacing: Float = 0f) =
        TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG).apply {
            textSize = size
            typeface = font
            this.color = color
            letterSpacing = spacing
        }

    private fun measure(text: String, size: Float, font: Typeface, spacing: Float = 0f) =
        paint(size, font, 0, spacing).measureText(text)

    /** Vẽ một dòng chữ có chân ở [y], dài quá [room] thì cắt bằng dấu ba chấm. */
    private fun text(
        text: String,
        x: Float,
        y: Float,
        size: Float,
        font: Typeface,
        color: Int,
        room: Float,
        align: Paint.Align = Paint.Align.LEFT,
        spacing: Float = 0f,
    ) {
        val paint = paint(size, font, color, spacing)
        val shown =
            if (room == Float.MAX_VALUE) {
                text
            } else {
                TextUtils.ellipsize(text, paint, room, TextUtils.TruncateAt.END).toString()
            }
        paint.textAlign = align
        // Chữ trên ô hôm nay đã có nền riêng, thêm bóng chỉ làm nhoè.
        if (colors.shadow != 0 && color != colors["onToday"]) {
            paint.setShadowLayer(2f, 0f, 0.5f, colors.shadow)
        }
        canvas.drawText(shown, x, y, paint)
    }

    private fun fill(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }

    private fun dashes(x1: Float, y1: Float, x2: Float, y2: Float, color: Int) {
        val paint = fill(color)
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 1.5f
        paint.pathEffect = DashPathEffect(floatArrayOf(4f, 3f), 0f)
        val path =
            Path().apply {
                moveTo(x1, y1)
                lineTo(x2, y2)
            }
        canvas.drawPath(path, paint)
    }

    private companion object {
        const val BLOC = "bloc"
        const val CLEAN = "clean"
        const val MOON = "moon"
        const val GLASS = "glass"

        const val WIDE = 250
        const val HEADING = 22f
        const val MIN_ROW = 34f
        const val DAYS_AHEAD = 30

        val CENTER = Paint.Align.CENTER
        val END = Paint.Align.RIGHT

        const val OPAQUE = -0x1000000
        const val WHITE = -1

        // Tờ giấy của lịch bloc, sáng hay tối đều như nhau, giống trong app.
        val PAPER = 0xFFFFF6E4.toInt()
        val PAPER_RED = 0xFFC1291F.toInt()
        val PAPER_MARK = 0xFF8F3F04.toInt()
        val PAPER_TEXT = 0xFF2A1D16.toInt()
        val PAPER_MUTED = 0xFF665747.toInt()
    }
}

private fun Int.withAlpha(alpha: Float): Int =
    (this and 0xFFFFFF) or ((alpha * 255).toInt().coerceIn(0, 255) shl 24)

/** Ngày của tháng khác thì mờ đi. */
private fun Int.faded(): Int = withAlpha((this ushr 24) / 255f * 0.4f)
