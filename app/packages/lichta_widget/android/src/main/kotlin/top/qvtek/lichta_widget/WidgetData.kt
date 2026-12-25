package top.qvtek.lichta_widget

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale

/** Dữ liệu app soạn sẵn cho nhiều ngày; widget chỉ chọn ngày rồi vẽ. */
internal class WidgetData(private val json: JSONObject) {
    val weekStart = json.getInt("weekStart")
    val weekdays: List<String> = json.getJSONArray("weekdays").strings()
    val today: String = json.getString("today")
    val tomorrow: String = json.getString("tomorrow")
    val empty: String = json.getString("empty")
    val stale: String = json.getString("stale")
    val brightness: String = json.getString("brightness")
    val light = Palette(json.getJSONObject("light"))
    val dark = Palette(json.getJSONObject("dark"))
    private val days = json.getJSONObject("days")

    fun monthTitle(day: Calendar): String? =
        json.getJSONObject("months").optString(day.iso().take(7)).ifEmpty { null }

    fun day(day: Calendar): DayData? = days.optJSONObject(day.iso())?.let(::DayData)

    companion object {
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
    val heading: String = json.getString("heading")
    val label: String = json.getString("label")

    /** Ngày âm viết gọn cho ô lịch tháng. */
    val lunarCell: String = json.getString("lunarCell")
    val lunar: String = json.getString("lunar")
    val canChi: String = json.getString("canChi")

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
    val time: String = json.getString("time")

    /** Tên màu trong [Palette]. */
    val kind: String = json.getString("kind")
}

internal class Palette(private val json: JSONObject) {
    operator fun get(name: String): Int = json.getLong(name).toInt()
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

internal fun Calendar.plusDays(count: Int): Calendar =
    (clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, count) }
