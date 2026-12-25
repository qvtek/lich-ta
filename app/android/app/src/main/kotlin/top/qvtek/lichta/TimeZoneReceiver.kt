package top.qvtek.lichta

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import dev.fluttercommunity.workmanager.BackgroundWorker
import dev.fluttercommunity.workmanager.buildTaskInputData

/** Đổi giờ hoặc múi giờ thì tính lại lời nhắc, kể cả khi app đang tắt. */
class TimeZoneReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_TIMEZONE_CHANGED &&
            intent.action != Intent.ACTION_TIME_CHANGED
        ) {
            return
        }
        val request =
            OneTimeWorkRequestBuilder<BackgroundWorker>()
                .setInputData(buildTaskInputData("sync-reminders", null))
                .build()
        WorkManager
            .getInstance(context)
            .enqueueUniqueWork("sync-reminders-now", ExistingWorkPolicy.REPLACE, request)
    }
}
