package io.github.thomasmilici.superexp

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.hardware.input.InputManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.provider.Settings
import android.util.Log
import android.view.KeyEvent
import android.view.MotionEvent
import androidx.core.content.FileProvider
import com.limelight.Game
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.flame_engine.gamepads_android.GamepadsCompatibleActivity
import java.io.File
import kotlin.concurrent.thread

/** Ciò che Flutter non sa fare da solo: aprire lo streaming e accorgersi del ritorno, leggere il nome del dispositivo, installare un aggiornamento. */
class MainActivity : FlutterActivity(), GamepadsCompatibleActivity {
    private var onKey: ((KeyEvent) -> Boolean)? = null
    private var onMotion: ((MotionEvent) -> Boolean)? = null

    /** Chi aspetta la fine dello streaming. Riceve risposta quando SuperExp torna davanti. */
    private var waiting: MethodChannel.Result? = null
    private var left = false
    private val engine by lazy { Engine(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "superexp/android").setMethodCallHandler { call, result ->
            when (call.method) {
                "deviceName" -> result.success(deviceName())
                "linked" -> ask(result) { engine.isLinked(call.apollo()) }
                "link" -> ask(result) { engine.link(call.apollo(), call.argument("pin")!!) }
                "stream" -> stream(call, result)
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

    private fun open(intent: Intent?): Boolean = try {
        intent?.let { startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } != null
    } catch (_: ActivityNotFoundException) {
        false
    }

    private fun MethodCall.apollo() = Apollo(argument("host")!!, argument("port")!!)

    /** Chiede ad Apollo fuori dal filo principale. Se non risponde, dall'altra parte arriva l'errore "unreachable". */
    private fun <T> ask(result: MethodChannel.Result, then: (T) -> Unit = result::success, question: () -> T) = thread {
        val answer = runCatching(question).onFailure { Log.w("SuperExp", "Apollo non ha risposto", it) }
        runOnUiThread { answer.fold(then) { result.error("unreachable", it.message, null) } }
    }

    private fun stream(call: MethodCall, result: MethodChannel.Result) =
        ask(result, then = { game: Intent? ->
            if (game == null) return@ask result.error("no_entry", null, null)
            Game.problem = null
            Game.stats = null
            left = false
            waiting = result
            startActivity(game)
        }) { engine.prepare(call.apollo(), call.argument("app")!!, Choices(call.arguments<Map<String, Any?>>()!!)) }

    override fun onPause() {
        super.onPause()
        left = true
    }

    override fun onResume() {
        super.onResume()
        if (!left) return
        waiting?.success(mapOf("problem" to Game.problem, "loss" to Game.stats?.get(0), "decode" to Game.stats?.get(1)))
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
}
