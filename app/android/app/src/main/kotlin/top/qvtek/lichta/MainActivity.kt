package top.qvtek.lichta

import android.app.PendingIntent
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lichta/settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openAppSettings" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null),
                            ),
                        )
                        result.success(null)
                    }
                    "lostAlarms" -> {
                        val ids = call.arguments<List<Int>>().orEmpty()
                        result.success(ids.filterNot(::hasAlarm))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Báo thức còn trong hệ thống thì PendingIntent của nó còn. Intent phải
     * trùng với cái flutter_local_notifications tạo ra lúc đặt.
     */
    private fun hasAlarm(id: Int): Boolean =
        PendingIntent.getBroadcast(
            this,
            id,
            Intent(this, ScheduledNotificationReceiver::class.java),
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        ) != null
}
