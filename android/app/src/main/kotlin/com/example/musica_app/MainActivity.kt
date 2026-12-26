package com.example.musica_app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.storage.StorageManager
import android.provider.DocumentsContract
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : AudioServiceActivity() {
    private val dirChannel = "musica_app/dir"
    private val requestCodeDir = 7421
    private var pendingDirResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
