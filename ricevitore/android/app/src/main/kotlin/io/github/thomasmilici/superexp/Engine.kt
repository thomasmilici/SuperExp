package io.github.thomasmilici.superexp

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.util.Base64
import android.view.InputDevice
import com.limelight.Game
import com.limelight.binding.PlatformBinding
import com.limelight.nvstream.http.ComputerDetails
import com.limelight.nvstream.http.NvHTTP
import com.limelight.nvstream.http.PairingManager.PairState
import java.io.ByteArrayInputStream
import java.security.cert.CertificateFactory
import java.security.cert.X509Certificate

/** Un Apollo sulla rete di casa. */
data class Apollo(val host: String, val port: Int)

/**
 * Il motore di Moonlight (modulo "motore") visto da SuperExp: abbinarsi ad Apollo e trovare la voce da aprire.
 * Parla con la rete: va chiamato fuori dal filo principale. Se Apollo non risponde lancia IOException o XmlPullParserException.
 */
class Engine(private val activity: Activity) {
    private val certificates = activity.getSharedPreferences("apollo", Context.MODE_PRIVATE)

    /** Vero se quell'Apollo conosce già questo dispositivo. */
    fun isLinked(apollo: Apollo): Boolean = connect(apollo).run { getPairState(getServerInfo(true)) == PairState.PAIRED }

    /** Bussa ad Apollo e aspetta che qualcuno gli dia [pin]. */
    fun link(apollo: Apollo, pin: String): Boolean {
        // Senza il certificato di prima: se Apollo è stato reinstallato non vale più.
        val http = connect(apollo, null)
        if (http.pairingManager.pair(http.getServerInfo(true), pin) != PairState.PAIRED) return false
        certificates.edit().putString(apollo.host, Base64.encodeToString(http.pairingManager.pairedCert.encoded, Base64.NO_WRAP)).commit()
        return true
    }

    /** L'apertura della voce [app], già pronta. Null se Apollo non ha quella voce. */
    fun prepare(apollo: Apollo, app: String, choices: Choices): Intent? {
        val http = connect(apollo)
        val info = http.getServerInfo(true)
        val entry = http.getAppByName(app) ?: return null
        choices.save(activity, onScreen = !hasGamepad() && activity.packageManager.hasSystemFeature(PackageManager.FEATURE_TOUCHSCREEN))
        return Intent(activity, Game::class.java)
            .putExtra(Game.EXTRA_HOST, apollo.host)
            .putExtra(Game.EXTRA_PORT, apollo.port)
            .putExtra(Game.EXTRA_HTTPS_PORT, http.getHttpsPort(info))
            .putExtra(Game.EXTRA_APP_NAME, entry.appName)
            .putExtra(Game.EXTRA_APP_ID, entry.appId)
            .putExtra(Game.EXTRA_APP_HDR, entry.isHdrSupported)
            .putExtra(Game.EXTRA_SERVER_CERT, certificate(apollo)?.encoded)
    }

    private fun connect(apollo: Apollo, certificate: X509Certificate? = certificate(apollo)) =
        NvHTTP(ComputerDetails.AddressTuple(apollo.host, apollo.port), 0, null, certificate, PlatformBinding.getCryptoProvider(activity))

    private fun certificate(apollo: Apollo): X509Certificate? = certificates.getString(apollo.host, null)?.let {
        CertificateFactory.getInstance("X.509").generateCertificate(ByteArrayInputStream(Base64.decode(it, Base64.NO_WRAP))) as X509Certificate
    }

    private fun hasGamepad() = InputDevice.getDeviceIds().any { id ->
        InputDevice.getDevice(id)?.let { !it.isVirtual && it.supportsSource(InputDevice.SOURCE_GAMEPAD) } == true
    }
}
