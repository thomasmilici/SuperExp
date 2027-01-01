package io.github.thomasmilici.superexp

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.hardware.input.InputManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.provider.Settings
import android.view.KeyEvent
import android.view.MotionEvent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.flame_engine.gamepads_android.GamepadsCompatibleActivity
import java.io.File

/** Ciò che Flutter non sa fare da solo: aprire Moonlight e accorgersi del ritorno, leggere il nome del dispositivo, installare un aggiornamento. */
class MainActivity : FlutterActivity(), GamepadsCompatibleActivity {
    private var onKey: ((KeyEvent) -> Boolean)? = null
    private var onMotion: ((MotionEvent) -> Boolean)? = null

    /** Chi aspetta la fine dello streaming. Riceve risposta quando SuperExp torna davanti. */
    private var waiting: MethodChannel.Result? = null
    private var left = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "superexp/android").setMethodCallHandler { call, result ->
            when (call.method) {
                "deviceName" -> result.success(deviceName())
                "moonlight" -> result.success(moonlight())
                "openMoonlight" -> result.success(open(moonlight()?.let(packageManager::getLaunchIntentForPackage)))
                "getMoonlight" -> result.success(
                    open(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$MOONLIGHT"))) ||
                        open(Intent(Intent.ACTION_VIEW, Uri.parse("https://github.com/moonlight-stream/moonlight-android/releases/latest")))
                )
                "stream" -> stream(call.argument("uuid"), call.argument("pc")!!, call.argument("app")!!, result)
                "install" -> result.success(install(File(call.arguments as String)))
                else -> result.notImplemented()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        turn()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        turn()
    }

    /** Un tablet si usa in tutti i versi. Un telefono in verticale sarebbe troppo stretto, e una TV non si gira. */
    private fun turn() {
        val now = resources.configuration
        val tv = now.uiMode and Configuration.UI_MODE_TYPE_MASK == Configuration.UI_MODE_TYPE_TELEVISION
        requestedOrientation = if (!tv && now.smallestScreenWidthDp >= 600) ActivityInfo.SCREEN_ORIENTATION_FULL_USER else ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
    }

    private fun deviceName(): String =
        Settings.Global.getString(contentResolver, Settings.Global.DEVICE_NAME)?.takeIf { it.isNotBlank() } ?: Build.MODEL

    private fun moonlight(): String? = listOf(MOONLIGHT, ARTEMIS).firstOrNull { packageManager.getLaunchIntentForPackage(it) != null }

    private fun open(intent: Intent?): Boolean = try {
        intent?.let { startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } != null
    } catch (_: ActivityNotFoundException) {
        false
    }

    /** La stessa attività che Moonlight usa per le sue scorciatoie. Apre la voce [app] senza passare dalle sue schermate. */
    private fun stream(uuid: String?, pc: String, app: String, result: MethodChannel.Result) {
        val target = moonlight() ?: return result.success(false)
        val intent = Intent(Intent.ACTION_DEFAULT)
            .setClassName(target, "com.limelight.ShortcutTrampoline")
            .putExtra("UUID", uuid)
            .putExtra("Name", pc)
            .putExtra("AppName", app)
            // Se Moonlight era già aperto, sotto al gioco resterebbe il suo elenco: a fine partita si vedrebbe quello e non SuperExp.
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TASK)
        waiting?.success(true)
        waiting = null
        left = false
        if (open(intent)) waiting = result else result.success(false)
    }

    override fun onPause() {
        super.onPause()
        left = true
    }

    override fun onResume() {
        super.onResume()
        if (!left) return
        waiting?.success(true)
        waiting = null
    }

    override fun onDestroy() {
        waiting = null
        super.onDestroy()
    }

    /** Apre l'installazione di Android, che chiede sempre conferma a chi usa il dispositivo. */
    private fun install(apk: File): Boolean = open(
        Intent(Intent.ACTION_VIEW)
            .setDataAndType(FileProvider.getUriForFile(this, "$packageName.file", apk), "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    )

    // Android fa passare i tasti del controller dall'attività: da qui arrivano al pacchetto gamepads, che li manda a Flutter.
    override fun dispatchKeyEvent(event: KeyEvent): Boolean = onKey?.invoke(event) == true || super.dispatchKeyEvent(event)
    override fun dispatchGenericMotionEvent(event: MotionEvent): Boolean = onMotion?.invoke(event) == true || super.dispatchGenericMotionEvent(event)
    override fun registerKeyEventHandler(handler: (KeyEvent) -> Boolean) { onKey = handler }
    override fun registerMotionEventHandler(handler: (MotionEvent) -> Boolean) { onMotion = handler }
    override fun registerInputDeviceListener(listener: InputManager.InputDeviceListener, handler: Handler?) =
        (getSystemService(INPUT_SERVICE) as InputManager).registerInputDeviceListener(listener, handler)

    private companion object {
        const val MOONLIGHT = "com.limelight"
        /** Versione di Moonlight scritta dall'autore di Apollo. */
        const val ARTEMIS = "com.limelight.noir"
    }
}
