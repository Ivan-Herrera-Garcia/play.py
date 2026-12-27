package lab.playpy.poc;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.Insets;
import android.graphics.Typeface;
import android.media.MediaMetadata;
import android.media.browse.MediaBrowser;
import android.media.session.MediaController;
import android.media.session.PlaybackState;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.InputType;
import android.util.Log;
import android.view.KeyEvent;
import android.view.View;
import android.view.WindowInsets;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/**
 * PoC de laboratorio: cliente minimo MediaBrowser/MediaController (sin AndroidX).
 * Solo debe apuntar a una build debug propia en un emulador o dispositivo propio.
 */
public class MainActivity extends Activity {

    private static final String TAG = "PlayPyLab";
    private static final String DEFAULT_PACKAGE = "com.example.musica_app";
    private static final String SERVICE_CLASS = "com.ryanheise.audioservice.AudioService";
    private static final String RECEIVER_CLASS = "com.ryanheise.audioservice.MediaButtonReceiver";
    private static final String ACTION_NOTIFICATION_DELETE =
            "com.ryanheise.audioservice.intent.action.ACTION_NOTIFICATION_DELETE";

    private EditText etPackage;
    private TextView tvEstado;
    private TextView tvLog;

    private Handler mainHandler;
    private MediaBrowser browser;
    private MediaController controller;

    private String estadoConexion = "Desconectado";
    private String ultimaMetadata = "Metadata: (sin datos; reproduce una pista en la app)";
    private String ultimoPlayback = "PlaybackState: (sin datos)";

    private final MediaController.Callback callback = new MediaController.Callback() {
        @Override
        public void onMetadataChanged(MediaMetadata metadata) {
            mostrarMetadata(metadata);
        }

        @Override
        public void onPlaybackStateChanged(PlaybackState state) {
            mostrarPlaybackState(state);
        }

        @Override
        public void onSessionDestroyed() {
            log("onSessionDestroyed: el servicio cerro la sesion");
            estadoConexion = "Sesion destruida";
            refreshEstado();
        }

        @Override
        public void onSessionEvent(String event, Bundle extras) {
            log("Evento de sesion: " + event);
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        mainHandler = new Handler(Looper.getMainLooper());
        final View raiz = crearUi();
        setContentView(raiz);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            final int base = dp(16);
            raiz.setOnApplyWindowInsetsListener(new View.OnApplyWindowInsetsListener() {
                @Override
                public WindowInsets onApplyWindowInsets(View v, WindowInsets insets) {
                    Insets bars = insets.getInsets(
                            WindowInsets.Type.systemBars() | WindowInsets.Type.ime());
                    v.setPadding(base + bars.left, base + bars.top,
                            base + bars.right, base + bars.bottom);
                    return insets;
                }
            });
        }
        refreshEstado();
        log("PoC listo. Paquete por defecto: " + DEFAULT_PACKAGE
                + " (uid " + android.os.Process.myUid() + ")");
    }

    @Override
    protected void onDestroy() {
        log("onDestroy: desconectando");
        desconectar(false);
        super.onDestroy();
    }

    private View crearUi() {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(16), dp(16), dp(16), dp(16));
        root.setBackgroundColor(Color.WHITE);

        TextView etiqueta = new TextView(this);
        etiqueta.setText("Paquete de la app objetivo (build debug propia):");
        root.addView(etiqueta);

        etPackage = new EditText(this);
        etPackage.setText(DEFAULT_PACKAGE);
        etPackage.setSingleLine(true);
        etPackage.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        root.addView(etPackage, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        LinearLayout fila1 = new LinearLayout(this);
        fila1.setOrientation(LinearLayout.HORIZONTAL);
        fila1.addView(boton("Conectar", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                conectar();
            }
        }));
        fila1.addView(boton("Desconectar", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                desconectar(true);
            }
        }));
        root.addView(fila1);

        LinearLayout fila2 = new LinearLayout(this);
        fila2.setOrientation(LinearLayout.HORIZONTAL);
        fila2.addView(boton("Anterior", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                transporte("skipToPrevious");
            }
        }));
        fila2.addView(boton("Play", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                transporte("play");
            }
        }));
        fila2.addView(boton("Pausa", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                transporte("pause");
            }
        }));
        fila2.addView(boton("Siguiente", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                transporte("skipToNext");
            }
        }));
        root.addView(fila2);

        LinearLayout fila3 = new LinearLayout(this);
        fila3.setOrientation(LinearLayout.HORIZONTAL);
        fila3.addView(boton("Broadcast boton", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                enviarBroadcastBoton();
            }
        }));
        fila3.addView(boton("Broadcast notif", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                enviarBroadcastNotif();
            }
        }));
        root.addView(fila3);

        tvEstado = new TextView(this);
        tvEstado.setTextSize(14);
        tvEstado.setTypeface(Typeface.DEFAULT_BOLD);
        tvEstado.setPadding(dp(4), dp(10), dp(4), dp(10));
        root.addView(tvEstado, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT));

        TextView etiquetaLog = new TextView(this);
        etiquetaLog.setText("Log (tambien en: adb logcat -s PlayPyLab:I):");
        root.addView(etiquetaLog);

        tvLog = new TextView(this);
        tvLog.setTypeface(Typeface.MONOSPACE);
        tvLog.setTextSize(11);
        tvLog.setTextIsSelectable(true);
        tvLog.setPadding(dp(4), dp(4), dp(4), dp(4));

        ScrollView scroll = new ScrollView(this);
        scroll.setLayoutParams(new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f));
        scroll.addView(tvLog, new ScrollView.LayoutParams(
                ScrollView.LayoutParams.MATCH_PARENT,
                ScrollView.LayoutParams.WRAP_CONTENT));
        root.addView(scroll);

        return root;
    }

    private Button boton(String texto, View.OnClickListener listener) {
        Button b = new Button(this);
        b.setText(texto);
        b.setAllCaps(false);
        b.setTextSize(12f);
        b.setMinWidth(0);
        b.setMinimumWidth(0);
        b.setPadding(0, dp(8), 0, dp(8));
        b.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        b.setOnClickListener(listener);
        return b;
    }

    @SuppressWarnings("deprecation")
    private void conectar() {
        String pkg = etPackage.getText().toString().trim();
        if (pkg.isEmpty()) {
            log("Paquete vacio");
            estadoConexion = "Indica un paquete";
            refreshEstado();
            return;
        }

        desconectar(false);
        final ComponentName component = new ComponentName(pkg, SERVICE_CLASS);
        log("Conectando a " + component.flattenToShortString());
        estadoConexion = "Conectando...";
        refreshEstado();

        try {
            browser = new MediaBrowser(this, component, new MediaBrowser.ConnectionCallback() {
                @Override
                public void onConnected() {
                    log("onConnected: servicio accesible");
                    estadoConexion = "Conectado a " + pkg;
                    refreshEstado();
                    try {
                        if (browser == null) {
                            log("browser nulo tras onConnected");
                            return;
                        }
                        log("Root ID: " + browser.getRoot());
                        controller = new MediaController(MainActivity.this, browser.getSessionToken());
                        controller.registerCallback(callback, mainHandler);
                        log("MediaController registrado en Handler main");
                        leerEstadoActual();
                    } catch (SecurityException e) {
                        log("SecurityException al crear MediaController: " + e);
                        estadoConexion = "SecurityException: " + e.getMessage();
                        refreshEstado();
                    } catch (RuntimeException e) {
                        log("Error al crear MediaController: " + e);
                        estadoConexion = "Error: " + e.getMessage();
                        refreshEstado();
                    }
                }

                @Override
                public void onConnectionSuspended() {
                    log("onConnectionSuspended");
                    estadoConexion = "Conexion suspendida";
                    refreshEstado();
                }

                @Override
                public void onConnectionFailed() {
                    log("onConnectionFailed: el servicio rechazo la conexion (esperado si exported=false)");
                    estadoConexion = "Conexion fallida (servicio no exportado o ausente)";
                    refreshEstado();
                }
            }, null);
            browser.connect();
        } catch (SecurityException e) {
            log("SecurityException al conectar: " + e);
            estadoConexion = "SecurityException: " + e.getMessage();
            refreshEstado();
            browser = null;
        } catch (RuntimeException e) {
            log("Error al conectar: " + e);
            estadoConexion = "Error: " + e.getMessage();
            refreshEstado();
            browser = null;
        }
    }

    private void desconectar(boolean avisar) {
        if (controller != null) {
            try {
                controller.unregisterCallback(callback);
            } catch (RuntimeException e) {
                log("Error al quitar callback: " + e);
            }
            controller = null;
        }
        if (browser != null) {
            try {
                if (browser.isConnected()) {
                    browser.disconnect();
                }
            } catch (RuntimeException e) {
                log("Error al desconectar: " + e);
            }
            browser = null;
        }
        if (avisar) {
            estadoConexion = "Desconectado";
            refreshEstado();
            log("Desconectado");
        }
    }

    private void leerEstadoActual() {
        MediaController c = controller;
        if (c == null) {
            return;
        }
        try {
            PlaybackState state = c.getPlaybackState();
            if (state != null) {
                mostrarPlaybackState(state);
            } else {
                log("PlaybackState inicial: null");
            }
            MediaMetadata metadata = c.getMetadata();
            if (metadata != null) {
                mostrarMetadata(metadata);
            } else {
                log("Metadata inicial: null (reproduce una pista en la app)");
            }
        } catch (RuntimeException e) {
            log("No se pudo leer el estado inicial: " + e);
        }
    }

    private void mostrarMetadata(MediaMetadata metadata) {
        if (metadata == null) {
            log("Metadata -> null");
            return;
        }
        String titulo = texto(metadata.getString(MediaMetadata.METADATA_KEY_TITLE));
        String artista = texto(metadata.getString(MediaMetadata.METADATA_KEY_ARTIST));
        String album = texto(metadata.getString(MediaMetadata.METADATA_KEY_ALBUM));

        if ("(vacio)".equals(titulo) && metadata.getDescription() != null
                && metadata.getDescription().getTitle() != null) {
            titulo = metadata.getDescription().getTitle().toString();
        }

        ultimaMetadata = "Titulo: " + titulo + " | Artista: " + artista + " | Album: " + album;
        log("Metadata -> " + ultimaMetadata);
        refreshEstado();
    }

    private void mostrarPlaybackState(PlaybackState state) {
        if (state == null) {
            ultimoPlayback = "PlaybackState: null";
            log(ultimoPlayback);
            refreshEstado();
            return;
        }
        String nombre = nombreEstado(state.getState());
        String resumen = "Estado: " + nombre + " (" + state.getState() + ")"
                + ", pos=" + state.getPosition() + " ms"
                + ", speed=" + String.format(Locale.US, "%.2f", state.getPlaybackSpeed());
        ultimoPlayback = resumen;
        log("PlaybackState -> " + resumen);
        refreshEstado();
    }

    private String nombreEstado(int estado) {
        switch (estado) {
            case PlaybackState.STATE_NONE:
                return "NONE";
            case PlaybackState.STATE_STOPPED:
                return "STOPPED";
            case PlaybackState.STATE_PAUSED:
                return "PAUSED";
            case PlaybackState.STATE_PLAYING:
                return "PLAYING";
            case PlaybackState.STATE_FAST_FORWARDING:
                return "FAST_FORWARDING";
            case PlaybackState.STATE_REWINDING:
                return "REWINDING";
            case PlaybackState.STATE_BUFFERING:
                return "BUFFERING";
            case PlaybackState.STATE_ERROR:
                return "ERROR";
            case PlaybackState.STATE_CONNECTING:
                return "CONNECTING";
            case PlaybackState.STATE_SKIPPING_TO_PREVIOUS:
                return "SKIPPING_TO_PREVIOUS";
            case PlaybackState.STATE_SKIPPING_TO_NEXT:
                return "SKIPPING_TO_NEXT";
            case PlaybackState.STATE_SKIPPING_TO_QUEUE_ITEM:
                return "SKIPPING_TO_QUEUE_ITEM";
            default:
                return "DESCONOCIDO(" + estado + ")";
        }
    }

    private void transporte(String accion) {
        MediaController c = controller;
        if (c == null) {
            log("Sin conexion: pulsa Conectar primero");
            return;
        }
        try {
            MediaController.TransportControls tc = c.getTransportControls();
            if (tc == null) {
                log("TransportControls nulo");
                return;
            }
            if ("play".equals(accion)) {
                tc.play();
            } else if ("pause".equals(accion)) {
                tc.pause();
            } else if ("skipToNext".equals(accion)) {
                tc.skipToNext();
            } else if ("skipToPrevious".equals(accion)) {
                tc.skipToPrevious();
            } else {
                log("Accion desconocida: " + accion);
                return;
            }
            log("TransportControls." + accion + "() enviado");
        } catch (SecurityException e) {
            log("SecurityException en " + accion + ": " + e);
            estadoConexion = "SecurityException: " + e.getMessage();
            refreshEstado();
        } catch (RuntimeException e) {
            log("Error en " + accion + ": " + e);
            estadoConexion = "Error: " + e.getMessage();
            refreshEstado();
        }
    }

    private void enviarBroadcastBoton() {
        String pkg = etPackage.getText().toString().trim();
        if (pkg.isEmpty()) {
            log("Paquete vacio");
            return;
        }
        try {
            ComponentName component = new ComponentName(pkg, RECEIVER_CLASS);
            Intent intent = new Intent(Intent.ACTION_MEDIA_BUTTON);
            intent.setComponent(component);
            intent.putExtra(Intent.EXTRA_KEY_EVENT,
                    new KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_MEDIA_PAUSE));
            log("Broadcast MEDIA_BUTTON(PAUSE) -> " + component.flattenToShortString()
                    + " (uid " + android.os.Process.myUid() + ")");
            sendBroadcast(intent);
            log("sendBroadcast(MEDIA_BUTTON) ejecutado (entrega asincrona)");
        } catch (RuntimeException e) {
            log("Error en broadcast de boton: " + e);
        }
    }

    private void enviarBroadcastNotif() {
        String pkg = etPackage.getText().toString().trim();
        if (pkg.isEmpty()) {
            log("Paquete vacio");
            return;
        }
        try {
            ComponentName component = new ComponentName(pkg, RECEIVER_CLASS);
            Intent intent = new Intent(ACTION_NOTIFICATION_DELETE);
            intent.setComponent(component);
            log("Broadcast ACTION_NOTIFICATION_DELETE -> "
                    + component.flattenToShortString()
                    + " (uid " + android.os.Process.myUid() + ")");
            sendBroadcast(intent);
            log("sendBroadcast(ACTION_NOTIFICATION_DELETE) ejecutado (entrega asincrona)");
        } catch (RuntimeException e) {
            log("Error en broadcast de notificacion: " + e);
        }
    }

    private void refreshEstado() {
        if (tvEstado != null) {
            tvEstado.setText("Conexion: " + estadoConexion + "\n"
                    + ultimaMetadata + "\n"
                    + ultimoPlayback);
        }
    }

    private String texto(String valor) {
        if (valor == null || valor.trim().isEmpty()) {
            return "(vacio)";
        }
        return valor;
    }

    private void log(String mensaje) {
        Log.i(TAG, mensaje);
        if (tvLog != null) {
            String hora = new SimpleDateFormat("HH:mm:ss", Locale.US).format(new Date());
            tvLog.append("[" + hora + "] " + mensaje + "\n");
        }
    }

    private int dp(int valor) {
        return Math.round(valor * getResources().getDisplayMetrics().density);
    }
}
