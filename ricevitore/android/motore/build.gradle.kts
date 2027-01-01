import java.net.URI
import java.security.MessageDigest
import java.util.zip.ZipInputStream

// Il motore di Moonlight per Android, versione 12.2. Da dove viene e che cosa è cambiato: LEGGIMI.md
plugins {
    id("com.android.library")
}

android {
    namespace = "com.limelight"
    compileSdk = 37
    defaultConfig {
        minSdk = 24
        consumerProguardFiles("regole.pro")
        buildConfigField("boolean", "ROOT_BUILD", "false")
    }
    buildFeatures { buildConfig = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    lint { abortOnError = false }
}

dependencies {
    implementation("org.bouncycastle:bcprov-jdk18on:1.85.2")
    implementation("org.bouncycastle:bcpkix-jdk18on:1.85")
    implementation("org.jcodec:jcodec:0.2.5")
    implementation("com.squareup.okhttp3:okhttp:5.5.0")
    implementation("com.github.cgutman:ShieldControllerExtensions:1.0.1")
}

/**
 * La parte in C (rete, audio, correzione degli errori) si prende già compilata dal pacchetto che F-Droid costruisce dai sorgenti della stessa versione.
 * L'impronta scritta qui esclude qualsiasi altro file. Per una versione nuova si cambiano insieme questi due valori e i sorgenti in src.
 */
abstract class PrendiLibrerie : DefaultTask() {
    @get:Input abstract val indirizzi: ListProperty<String>
    @get:Input abstract val impronta: Property<String>
    @get:OutputDirectory abstract val cartella: DirectoryProperty

    @TaskAction
    fun prendi() {
        val pacchetto = indirizzi.get().firstNotNullOfOrNull { runCatching { URI(it).toURL().openStream().use { dati -> dati.readBytes() } }.getOrNull() }
            ?: throw GradleException("Non riesco a scaricare Moonlight da F-Droid.")
        val trovata = MessageDigest.getInstance("SHA-256").digest(pacchetto).joinToString("") { "%02x".format(it) }
        if (trovata != impronta.get()) throw GradleException("Moonlight scaricato da F-Droid non ha l'impronta attesa: $trovata")
        ZipInputStream(pacchetto.inputStream()).use { zip ->
            generateSequence { zip.nextEntry }.filter { it.name.matches(Regex("lib/[a-z0-9_-]+/libmoonlight-core\\.so")) }.forEach {
                cartella.get().file(it.name.removePrefix("lib/")).asFile.apply { parentFile.mkdirs() }.writeBytes(zip.readBytes())
            }
        }
    }
}

val prendiLibrerie = tasks.register<PrendiLibrerie>("prendiLibrerie") {
    indirizzi = listOf("https://f-droid.org/repo/com.limelight_315.apk", "https://f-droid.org/archive/com.limelight_315.apk")
    impronta = "f8b3312f9ab09df0d882564ffc84aa39f65f4b406ae73f7f595e3debe2963f48"
}
androidComponents.onVariants { it.sources.jniLibs?.addGeneratedSourceDirectory(prendiLibrerie, PrendiLibrerie::cartella) }
