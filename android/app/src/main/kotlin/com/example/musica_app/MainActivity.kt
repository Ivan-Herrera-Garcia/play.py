package com.example.musica_app

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.audiofx.Visualizer
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.storage.StorageManager
import android.provider.DocumentsContract
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : AudioServiceActivity() {
    private val dirChannel = "musica_app/dir"
    private val visualizadorChannel = "musica_app/visualizador"
    private val visualizadorDatosChannel = "musica_app/visualizador_datos"
    private val descargasChannel = "musica_app/descargas_fondo"
    private val requestCodeDir = 7421
    private var pendingDirResult: MethodChannel.Result? = null
    private var visualizador: Visualizer? = null
    private var visualizadorSesion = 0
    private var visualizadorSink: EventChannel.EventSink? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, descargasChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "iniciar" -> {
                        try {
                            val intent = Intent(this, ServicioDescargas::class.java).apply {
                                action = ServicioDescargas.ACCION_INICIAR
                                putExtra(ServicioDescargas.EXTRA_PROGRESO, -1)
                            }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                ContextCompat.startForegroundService(this, intent)
                            } else {
                                startService(intent)
                            }
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("sin_foreground", e.localizedMessage, null)
                        }
                    }
                    "actualizar" -> {
                        try {
                            val progreso = (call.argument<Int>("progreso") ?: -1)
                                .coerceIn(-1, 100)
                            val intent = Intent(this, ServicioDescargas::class.java).apply {
                                action = ServicioDescargas.ACCION_ACTUALIZAR
                                putExtra(ServicioDescargas.EXTRA_PROGRESO, progreso)
                            }
                            startService(intent)
                        } catch (_: Exception) {
                        }
                        result.success(null)
                    }
                    "detener" -> {
                        try {
                            stopService(Intent(this, ServicioDescargas::class.java))
                        } catch (_: Exception) {
                        }
                        result.success(null)
                    }
                    "consumirInterrupcion" -> {
                        result.success(ServicioDescargas.consumirInterrupcion())
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, dirChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "elegirDirectorio") {
                    if (pendingDirResult != null) {
                        result.error("busy", "Ya hay un selector de carpeta abierto.", null)
                        return@setMethodCallHandler
                    }
                    pendingDirResult = result
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivityForResult(intent, requestCodeDir)
                    } catch (e: Exception) {
                        pendingDirResult = null
                        result.error("launch_failed", e.localizedMessage, null)
                    }
                } else {
                    result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, visualizadorDatosChannel)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    visualizadorSink = events
                }

                override fun onCancel(arguments: Any?) {
                    visualizadorSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, visualizadorChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "iniciar" -> {
                        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
                            PackageManager.PERMISSION_GRANTED
                        ) {
                            result.error("permiso", "Se requiere permiso de micrófono.", null)
                            return@setMethodCallHandler
                        }
                        val sesion = call.argument<Int>("sesion")
                        if (sesion == null || sesion <= 0) {
                            result.error("sin_sesion", "Sesión de audio no disponible.", null)
                            return@setMethodCallHandler
                        }
                        try {
                            iniciarVisualizador(sesion)
                            result.success(null)
                        } catch (e: UnsupportedOperationException) {
                            result.error("no_soportado", "El dispositivo no soporta Visualizer.", null)
                        } catch (e: SecurityException) {
                            result.error("permiso", e.localizedMessage, null)
                        } catch (e: Exception) {
                            result.error("error_interno", e.localizedMessage, null)
                        }
                    }
                    "detener" -> {
                        detenerVisualizador()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun iniciarVisualizador(sesion: Int) {
        if (visualizador != null && visualizadorSesion == sesion) return
        detenerVisualizador()
        var nuevo: Visualizer? = null
        try {
            val visualizer = Visualizer(sesion)
            nuevo = visualizer
            val rango = Visualizer.getCaptureSizeRange()
            visualizer.captureSize = 512.coerceIn(rango[0], rango[1])
            visualizer.scalingMode = Visualizer.SCALING_MODE_NORMALIZED
            val tasa = (Visualizer.getMaxCaptureRate() / 2).coerceIn(1000, 10000)
            visualizer.setDataCaptureListener(
                object : Visualizer.OnDataCaptureListener {
                    override fun onWaveFormDataCapture(
                        visualizer: Visualizer?,
                        waveform: ByteArray?,
                        samplingRate: Int
                    ) {
                        // Solo se dibuja el espectro; no se necesita forma de onda.
                    }

                    override fun onFftDataCapture(
                        visualizer: Visualizer?,
                        fft: ByteArray?,
                        samplingRate: Int
                    ) {
                        if (fft == null || fft.isEmpty()) return
                        val bandas = calcularBandas(fft, 24)
                        mainHandler.post {
                            if (visualizador === visualizer) {
                                visualizadorSink?.success(bandas)
                            }
                        }
                    }
                },
                tasa,
                false,
                true
            )
            visualizer.enabled = true
            visualizador = visualizer
            visualizadorSesion = sesion
        } catch (e: Exception) {
            try {
                nuevo?.release()
            } catch (_: Exception) {
            }
            throw e
        }
    }

    private fun detenerVisualizador() {
        val actual = visualizador
        visualizador = null
        visualizadorSesion = 0
        if (actual != null) {
            try {
                actual.setDataCaptureListener(null, 0, false, false)
                actual.enabled = false
                actual.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun calcularBandas(fft: ByteArray, nBandas: Int): List<Double> {
        val total = fft.size
        val bandas = ArrayList<Double>(nBandas)
        for (b in 0 until nBandas) {
            val inicio = ((Math.pow(b.toDouble() / nBandas, 1.6) * total) + 1.0)
                .toInt()
                .coerceIn(0, total - 1)
            val fin = (Math.pow((b + 1).toDouble() / nBandas, 1.6) * total)
                .toInt()
                .coerceIn(inicio + 1, total)
            var suma = 0.0
            var maximo = 0
            for (i in inicio until fin) {
                val v = fft[i].toInt() and 0xFF
                suma += v
                if (v > maximo) maximo = v
            }
            val promedio = if (fin > inicio) suma / (fin - inicio) else 0.0
            val valor = ((promedio * 0.65 + maximo * 0.35) / 127.0).coerceIn(0.0, 1.0)
            bandas.add(valor)
        }
        return bandas
    }

    override fun onPause() {
        detenerVisualizador()
        super.onPause()
    }

    override fun onStop() {
        detenerVisualizador()
        super.onStop()
    }

    override fun onDestroy() {
        detenerVisualizador()
        visualizadorSink = null
        super.onDestroy()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        detenerVisualizador()
        visualizadorSink = null
        try {
            stopService(Intent(this, ServicioDescargas::class.java))
        } catch (_: Exception) {
        }
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == requestCodeDir) {
            val result = pendingDirResult
            pendingDirResult = null
            if (result == null) return
            if (resultCode != Activity.RESULT_OK) {
                result.success(null) // canceló
                return
            }
            val uri = data?.data
            if (uri == null) {
                result.success(null)
                return
            }
            val path = treeUriToPath(uri)
            if (path == null) {
                result.error(
                    "unsupported_uri",
                    "No se pudo resolver la carpeta a una ruta local.",
                    null
                )
            } else {
                result.success(path)
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    /**
     * Resuelve un tree URI de SAF del proveedor de almacenamiento externo a su
     * ruta local. Solo acepta volúmenes locales (primario o extraíbles);
     * proveedores en la nube u otros devuelven null para que la app caiga a la
     * selección múltiple de pistas.
     */
    private fun treeUriToPath(uri: Uri): String? {
        if (uri.authority != "com.android.externalstorage.documents") return null
        val docId = try {
            DocumentsContract.getTreeDocumentId(uri)
        } catch (_: Exception) {
            return null
        }
        if (docId.startsWith("raw:")) {
            val raw = docId.removePrefix("raw:")
            return raw.takeIf { it.isNotEmpty() && File(it).isDirectory }
        }
        val sep = docId.indexOf(':')
        if (sep <= 0) return null
        val volumeId = docId.substring(0, sep)
        val relPath = docId.substring(sep + 1)
        val root = if (volumeId.equals("primary", ignoreCase = true)) {
            Environment.getExternalStorageDirectory()
        } else {
            volumeRoot(volumeId) ?: return null
        }
        val dir = if (relPath.isEmpty()) root else File(root, relPath)
        val rootCanonical = try {
            root.canonicalFile
        } catch (_: Exception) {
            return null
        }
        val dirCanonical = try {
            dir.canonicalFile
        } catch (_: Exception) {
            return null
        }
        val dentroDelVolumen = dirCanonical == rootCanonical ||
            dirCanonical.path.startsWith(rootCanonical.path + File.separator)
        if (!dentroDelVolumen || !dirCanonical.isDirectory) return null
        return dirCanonical.absolutePath
    }

    private fun volumeRoot(volumeId: String): File? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        val sm = getSystemService(Context.STORAGE_SERVICE) as? StorageManager ?: return null
        val normalizado = volumeId.replace("-", "").lowercase()
        return sm.storageVolumes.firstOrNull { v ->
            val uuid = v.uuid ?: return@firstOrNull false
            uuid.replace("-", "").lowercase() == normalizado ||
                uuid.equals(volumeId, ignoreCase = true)
        }?.directory
    }
}
