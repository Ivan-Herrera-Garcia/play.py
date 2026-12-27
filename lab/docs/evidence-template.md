# Plantilla de evidencia — Laboratorio Play.py

Copia esta plantilla a `lab/out/evidencia-<fecha>.md` (esa carpeta está ignorada por git)
y complétala con observaciones reales de tu emulador o dispositivo propio.

> **Sanitiza antes de compartir:** elimina rutas personales, números de serie reales,
> nombres de bibliotecas privadas, correos, cuentas y cualquier ruta de archivos ajenos
> al laboratorio. Usa `emulator-5554` o `<serial-redactado>` si aplica.

## 1. Contexto de la ejecución

| Campo | Valor |
|---|---|
| Fecha y hora | |
| Responsable | |
| Commit del repo (`git rev-parse --short HEAD`) | |
| Entorno | Emulador AVD / dispositivo físico propio |
| Snapshot o imagen del AVD | |
| Serial sanitizado | |
| Versión de Android (release / SDK) | |
| Modelo / ABI | |
| Build de Play.py | Debug (`flutter run`) / Release (solo Lab 4) |
| Paquete objetivo | `com.example.musica_app` |
| Versión de la app (`versionName` / `versionCode`) | |
| Resultado de `lab/scripts/preflight.ps1` (resumen sanitizado) | |

## 2. Resultados por laboratorio

| Lab | Hipótesis | Esperado | Observado | Evidencia sanitizada (archivo o extracto) | Veredicto |
|---|---|---|---|---|---|
| 1. PoC MediaBrowser y pausa | Un cliente externo puede enlazar al `AudioService` exportado y controlar la reproducción | `onConnected`, metadatos y `PlaybackState` visibles; `pause()` cambia el estado | | `lab/out/evidencia/lab1-*.png`, `logcat-playpylab.txt` | |
| 1b. Mitigación `exported="false"` (opcional, copia temporal) | Al no exportar el servicio, otra app no puede enlazar | `onConnectionFailed` o `SecurityException` visible en UI y logcat | | `lab/out/evidencia/lab1-exported-false.txt` | |
| 2. Inyección de cola vía `shared_prefs` | Con `run-as` (debug) se puede reescribir `FlutterSharedPreferences.xml` y la app adopta la cola inyectada | La app abre con título `PlayPy Lab` y la pista `files/playpy_lab.mp3`; respaldo crudo creado | | `lab/out/backups/<timestamp>/` (no compartir crudo sin sanitizar), captura de la app | |
| 3. MP3 con carátula gigante | Una carátula PNG de 6000×6000 incrustada en APIC incrementa el costo de escaneo/metadatos y la memoria | Aumento observable de PSS/RSS o tiempo de carga; sin corrupción del audio | | `lab/out/big-cover/big_cover.mp3` (hash), salida de `inspect-playpy.ps1`, `dumpsys meminfo` | |
| 4. Firma del APK release | El build release de este repo se firma con la clave debug | `apksigner verify --print-certs` muestra `CN=Android Debug` | | salida de `inspect-playpy.ps1` (sección firma), `apksigner` | |

## 3. Salidas crudas útiles (pegar solo lo sanitizado)

### 3.1 `preflight.ps1`

```text
(pegar resumen)
```

### 3.2 `inspect-playpy.ps1` (antes / durante / después)

```text
(pegar secciones: paquete, run-as, files/portadas, TOTAL PSS/RSS, media_session, firma)
```

### 3.3 `logcat` del PoC (`adb logcat -s PlayPyLab:I`)

```text
(pegar lineas relevantes)
```

### 3.4 Estado de preferencias antes y después (sanitizado)

| Elemento | Antes | Después de `inject-queue.ps1` | Después de `cleanup.ps1` |
|---|---|---|---|
| Respaldo crudo (`lab/out/backups/...`) | — | | |
| `flutter.titulo_biblioteca_audio` | | `PlayPy Lab` | |
| `flutter.cola_rutas_audio` (formato y longitud, no valor completo si contiene rutas reales) | | | |
| `flutter.rep_indice` / `flutter.rep_posicion_ms` | | `0` / `0` | |
| `flutter.rep_aleatorio` / `flutter.rep_repetir` | | `false` / `0` | |
| `files/playpy_lab.mp3` | | presente | ausente |

## 4. Limpieza y restauración

| Acción | Comando ejecutado | Resultado |
|---|---|---|
| Restaurar preferencias desde respaldo | `cleanup.ps1 -PrefsBackup <ruta> -Yes` | |
| Borrar `files/playpy_lab.mp3` y temporales | incluido en `cleanup.ps1` | |
| Borrar `/sdcard/Download/PlayPyLab` | incluido en `cleanup.ps1` | |
| Desinstalar PoC (`lab.playpy.poc`) | `cleanup.ps1 -UninstallPoc -Yes` | |
| Limpiar `lab/out` | `cleanup.ps1 -CleanLocal -Yes` (después de guardar evidencia) | |
| Restaurar snapshot del emulador / borrar datos | | |

## 5. Checklist de sanitización

- [ ] Sin serial real del dispositivo.
- [ ] Sin rutas de usuario de Windows (`C:\Users\...`) ni nombres personales.
- [ ] Sin nombres de canciones, artistas ni portadas de una biblioteca real.
- [ ] Sin tokens, cuentas, correos ni identificadores de cuenta.
- [ ] Sin capturas de notificaciones con información personal.
- [ ] Respaldos y XML crudos permanecen solo en `lab/out/` (ignorado por git) o se borran.
