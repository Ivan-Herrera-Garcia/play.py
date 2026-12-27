package com.example.musica_app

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
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

/**
 * Mantiene vivo el proceso mientras hay descargas activas y muestra su progreso.
 *
 * La descarga real sigue en Dart; este servicio solo es el ancla de primer plano.
 * No es exportado, no es sticky y se detiene si la tarea se elimina o el sistema
 * agota el tiempo permitido para el tipo dataSync.
 */
class ServicioDescargas : Service() {
    companion object {
        const val ACCION_INICIAR = "com.example.musica_app.descargas.INICIAR"
        const val ACCION_ACTUALIZAR = "com.example.musica_app.descargas.ACTUALIZAR"
        const val CANAL_ID = "com.ivan.musica.channel.descargas"
        const val NOTIFICACION_ID = 4712
        const val EXTRA_PROGRESO = "progreso"

        @Volatile
        var interrumpida: Boolean = false
            private set

        fun consumirInterrupcion(): Boolean {
            val valor = interrumpida
            interrumpida = false
            return valor
        }
    }

    private var enPrimerPlano = false

    override fun onCreate() {
        super.onCreate()
        crearCanal()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val accion = intent?.action
        if (accion != ACCION_INICIAR && accion != ACCION_ACTUALIZAR) {
            detener()
            return START_NOT_STICKY
        }
        val progreso = intent?.getIntExtra(EXTRA_PROGRESO, -1) ?: -1
        val porcentaje = if (progreso in 0..100) progreso else -1
        val notificacion = construirNotificacion(porcentaje)
        if (accion == ACCION_INICIAR || !enPrimerPlano) {
            try {
                ServiceCompat.startForeground(
                    this,
                    NOTIFICACION_ID,
                    notificacion,
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                    } else {
                        0
                    },
                )
                enPrimerPlano = true
            } catch (_: Exception) {
                enPrimerPlano = false
                interrumpida = true
                detener()
                return START_NOT_STICKY
            }
        } else {
            val gestor = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            gestor.notify(NOTIFICACION_ID, notificacion)
        }
        return START_NOT_STICKY
    }

    private fun construirNotificacion(porcentaje: Int): Notification {
        val intencion = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendiente = PendingIntent.getActivity(
            this,
            7422,
            intencion,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val texto = if (porcentaje >= 0) "$porcentaje%" else "Descargando audio…"
        val constructor = NotificationCompat.Builder(this, CANAL_ID)
            .setSmallIcon(R.drawable.ic_estado_descarga)
            .setContentTitle("Play.py")
            .setContentText(texto)
            .setContentIntent(pendiente)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setPriority(NotificationCompat.PRIORITY_LOW)
        if (porcentaje >= 0) {
            constructor.setProgress(100, porcentaje, false)
        } else {
            constructor.setProgress(0, 0, true)
        }
        return constructor.build()
    }

    private fun crearCanal() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val gestor = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (gestor.getNotificationChannel(CANAL_ID) != null) return
        val canal = NotificationChannel(
            CANAL_ID,
            "Descargas",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Progreso de descargas de audio"
            setShowBadge(false)
            enableVibration(false)
        }
        gestor.createNotificationChannel(canal)
    }

    private fun detener() {
        try {
            ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        } catch (_: Exception) {
        }
        enPrimerPlano = false
        val gestor = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        gestor.cancel(NOTIFICACION_ID)
        stopSelf()
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        interrumpida = true
        detener()
        super.onTimeout(startId, fgsType)
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        interrumpida = true
        detener()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        try {
            ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        } catch (_: Exception) {
        }
        val gestor = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        gestor.cancel(NOTIFICACION_ID)
        enPrimerPlano = false
        super.onDestroy()
    }
}
