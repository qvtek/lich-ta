package top.qvtek.lichta_widget

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale

/** Dữ liệu app soạn sẵn cho nhiều ngày; widget chỉ chọn ngày rồi vẽ. */
internal class WidgetData(private val json: JSONObject) {
    init {
        // Bản app khác soạn kiểu khác thì chờ app soạn lại.
        require(json.optInt("version") == VERSION)
    }

    /** Tên giao diện: bloc, clean, moon, glass. */
    val look: String = json.getString("look")
    val weekStart = json.getInt("weekStart")
    val weekdays: List<String> = json.getJSONArray("weekdays").strings()
    val today: String = json.getString("today")
    val free: String = json.getString("free")
    val lunarHeading: String = json.getString("lunarHeading")
    val stale: String = json.getString("stale")
    val brightness: String = json.getString("brightness")
    val light = Palette(json.getJSONObject("light"))
    val dark = Palette(json.getJSONObject("dark"))
    private val days = json.getJSONObject("days")

    fun day(day: Calendar): DayData? = days.optJSONObject(day.iso())?.let(::DayData)

    companion object {
        /** Khớp với HomeWidgetService.version bên app. */
        private const val VERSION = 2
        private const val KEY = "data"

        private fun prefs(context: Context) =
            context.getSharedPreferences("lichta_widget", Context.MODE_PRIVATE)

        fun save(context: Context, text: String) {
            prefs(context).edit().putString(KEY, text).commit()
        }

        /** Null khi app chưa mở lần nào, hoặc dữ liệu của bản khác không đọc được. */
        fun load(context: Context): WidgetData? =
            prefs(context).getString(KEY, null)?.let {
                runCatching { WidgetData(JSONObject(it)) }.getOrNull()
            }
    }
}

internal class DayData(json: JSONObject) {
    val weekday: String = json.getString("weekday")
    val label: String = json.getString("label")

    /** Ngày âm viết gọn cho ô lịch tháng. */
    val lunarCell: String = json.getString("lunarCell")

    /** Như "17/11 âm". */
    val lunar: String = json.getString("lunar")
    val lunarDay = json.getInt("lunarDay")
    val lunarMonth: String = json.getString("lunarMonth")

    /** Như "17 tháng 11". */
    val lunarTitle: String = json.getString("lunarTitle")
    val month: String = json.getString("month")
    val monthTitle: String = json.getString("monthTitle")

    /** Can chi của ngày. */
    val canChi: String = json.getString("canChi")
    val yearCanChi: String = json.getString("yearCanChi")

    /** Mùng 1 và rằm. */
    val isLunarMark = json.getBoolean("mark")
    val isRed = json.getBoolean("red")
    val items: List<ItemData> =
        json.getJSONArray("items").let { list ->
            List(list.length()) { ItemData(list.getJSONObject(it)) }
        }
}

internal class ItemData(json: JSONObject) {
    val title: String = json.getString("title")

    /** Giờ, ngày âm của giỗ, hoặc loại việc. */
    val note: String = json.getString("note")

    /** Tên màu trong [Palette]. */
    val kind: String = json.getString("kind")
}

internal class Palette(private val json: JSONObject) {
    operator fun get(name: String): Int = json.getLong(name).toInt()

    /** Bóng dưới chữ, chỉ nền trong suốt mới có. */
    val shadow: Int = json.optLong("shadow").toInt()

    /** Màu trời từ trên xuống, chỉ kiểu Đêm trăng mới có. */
    val sky: IntArray =
        json.getJSONArray("sky").let { list -> IntArray(list.length()) { list.getLong(it).toInt() } }

    val glows: List<Glow> =
        json.getJSONArray("glows").let { list ->
            List(list.length()) { Glow(list.getJSONObject(it)) }
        }
}

/** Một vệt màu loang; vị trí từ -1 tới 1 theo khung widget. */
internal class Glow(json: JSONObject) {
    val color = json.getLong("color").toInt()
    val x = json.getDouble("x").toFloat()
    val y = json.getDouble("y").toFloat()
    val radius = json.getDouble("radius").toFloat()
}

private fun JSONArray.strings() = List(length()) { getString(it) }

/** Ngày dạng 2026-12-25, không phụ thuộc ngôn ngữ của máy. */
internal fun Calendar.iso(): String =
    String.format(
        Locale.ROOT,
        "%04d-%02d-%02d",
        get(Calendar.YEAR),
        get(Calendar.MONTH) + 1,
        get(Calendar.DAY_OF_MONTH),
    )

/** 1 là thứ Hai, 7 là Chủ Nhật. */
internal fun Calendar.isoWeekday(): Int = (get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1

internal fun Calendar.plusDays(count: Int): Calendar =
    (clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, count) }
