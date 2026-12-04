package br.resonance.resonance

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.Process
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import java.io.File

/**
 * Serviço em primeiro plano (dataSync) que mantém o processo vivo enquanto o yt-dlp
 * baixa e converte. O trabalho em si é do plugin `extractor`; aqui só há a notificação.
 */
class DownloadService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val text = intent?.getStringExtra(TEXT) ?: ""
        val percent = intent?.getIntExtra(PERCENT, -1) ?: -1
        // Sempre entra em primeiro plano antes de parar: o Android exige isso.
        ServiceCompat.startForeground(
            this, ID, notification(text, percent),
            if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC else 0
        )
        if (intent == null || intent.getBooleanExtra(STOP, false)) finish()
        return START_NOT_STICKY
    }

    // Android 15 limita o tempo de serviços dataSync.
    override fun onTimeout(startId: Int, fgsType: Int) = finish()

    override fun onTaskRemoved(rootIntent: Intent?) = finish()

    private fun finish() {
        running = false
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun notification(text: String, percent: Int): Notification {
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, "Downloads", NotificationManager.IMPORTANCE_LOW)
            )
        }
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("Baixando para ouvir offline")
            .setContentText(text)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setProgress(100, percent.coerceAtLeast(0), percent < 0)
            .build()
    }

    companion object {
        private const val CHANNEL = "br.resonance.resonance.downloads"
        private const val ID = 7100
        private const val TEXT = "text"
        private const val PERCENT = "percent"
        private const val STOP = "stop"
        private var running = false

        fun show(context: Context, text: String, percent: Int) {
            val intent = Intent(context, DownloadService::class.java).putExtra(TEXT, text).putExtra(PERCENT, percent)
            if (running) {
                context.startService(intent)
            } else {
                ContextCompat.startForegroundService(context, intent)
                running = true
            }
        }

        /**
         * youtubedl-android só mata o Python; o FFmpeg filho segue vivo. Aqui são mortos
         * os processos do próprio app cuja linha de comando cita a pasta temporária.
         */
        fun killChildren(workPath: String) {
            if (workPath.isEmpty()) return
            val mine = Process.myPid()
            File("/proc").listFiles()?.forEach { dir ->
                val pid = dir.name.toIntOrNull() ?: return@forEach
                if (pid == mine) return@forEach
                val cmdline = try {
                    File(dir, "cmdline").readText()
                } catch (e: Exception) {
                    return@forEach // processo de outro usuário ou já encerrado
                }
                if (cmdline.contains("libffmpeg") && cmdline.contains(workPath)) Process.killProcess(pid)
            }
        }

        fun hide(context: Context) {
            if (!running) return
            running = false
            context.startService(Intent(context, DownloadService::class.java).putExtra(STOP, true))
        }
    }
}
