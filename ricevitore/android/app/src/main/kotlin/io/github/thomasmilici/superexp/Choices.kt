package io.github.thomasmilici.superexp

import android.content.Context
import android.preference.PreferenceManager

/**
 * Le regolazioni scelte in SuperExp, con i nomi usati da StreamSettings in streaming.dart. Il motore le legge dalle preferenze dell'app,
 * con i nomi di PreferenceConfiguration: si riscrivono tutte a ogni avvio, così vale sempre quello che SuperExp mostra.
 */
@Suppress("DEPRECATION")
class Choices(private val values: Map<String, Any?>) {
    private fun number(name: String) = (values[name] as Number).toInt()
    private fun on(name: String) = values[name] as Boolean

    fun save(context: Context, onScreen: Boolean) {
        PreferenceManager.getDefaultSharedPreferences(context).edit()
            .putString("list_resolution", "${number("width")}x${number("height")}")
            .putString("list_fps", "${number("fps")}")
            .putInt("seekbar_bitrate_kbps", number("kbps"))
            .putInt("superexp_packet_size", if (on("smallPackets")) 1024 else 1392)
            .putString("video_format", when (values["codec"]) { "hevc" -> "forceh265"; "av1" -> "forceav1"; "h264" -> "neverh265"; else -> "auto" })
            .putString("list_audio_config", when (values["audio"]) { "surround51" -> "51"; "surround71" -> "71"; else -> "2" })
            .putString("frame_pacing", if (on("pacing")) "balanced" else "latency")
            .putBoolean("checkbox_enable_hdr", on("hdr"))
            .putBoolean("checkbox_host_audio", on("audioOnPc"))
            .putBoolean("checkbox_flip_face_buttons", on("swapButtons"))
            .putBoolean("checkbox_enable_perf_overlay", on("stats"))
            .putBoolean("checkbox_show_onscreen_controls", onScreen)
            .putBoolean("checkbox_show_guide_button", false) // aprirebbe sopra al gioco la barra di Windows o di Steam
            .commit()
    }
}
