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
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import java.io.File

/**
 * Serviço em primeiro plano (dataSync) que mantém o processo vivo enquanto o yt-dlp
 * baixa e converte. O trabalho em si é do plugin `extractor`; aqui só há a notificação.
 *
 * O download continua mesmo se o app for removido dos recentes: o serviço segue de
 * pé, e o serviço de mídia (que segura o motor do Flutter onde o download roda) é
 * mantido ligado enquanto durar o download.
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

    private fun finish() {
        running = false
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun notification(text: String, percent: Int): Notification {
        ensureChannel(this)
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

        /** O app está na tela (então o resultado já aparece lá e não precisa de notificação). */
        @Volatile
        var appVisible = false

        private fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT >= 26) {
                context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                    NotificationChannel(CHANNEL, "Downloads", NotificationManager.IMPORTANCE_LOW)
                )
            }
        }

        fun show(context: Context, text: String, percent: Int) {
            val intent = Intent(context, DownloadService::class.java).putExtra(TEXT, text).putExtra(PERCENT, percent)
            if (running) {
                context.startService(intent)
            } else {
                ContextCompat.startForegroundService(context, intent)
                running = true
                // Mantém o serviço de mídia (e o motor do Flutter onde o download roda)
                // vivo mesmo se o app for removido dos recentes.
                try {
                    context.startService(Intent(context, com.ryanheise.audioservice.AudioService::class.java))
                } catch (e: Exception) {
                    // sem o serviço de mídia o download ainda roda enquanto o app existir
                }
            }
        }

        /** Resultado do download para quem saiu do app (concluído ou com falha). */
        fun done(context: Context, text: String) {
            if (appVisible) return
            ensureChannel(context)
            val open = PendingIntent.getActivity(
                context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
            )
            val notification = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentTitle("Download")
                .setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
            try {
                NotificationManagerCompat.from(context).notify(ID + 1, notification)
            } catch (e: SecurityException) {
                // sem permissão de notificações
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
