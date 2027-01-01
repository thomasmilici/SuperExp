# Il codice in C chiama questi metodi per nome.
-keep class com.limelight.nvstream.jni.** {*;}

# BouncyCastle carica per nome le classi che cifrano e leggono i certificati: tolte o rinominate, l'abbinamento fallisce.
-keep class org.bouncycastle.jcajce.provider.** {*;}
-keep class org.bouncycastle.jcajce.spec.** {*;}
-keep class org.bouncycastle.jce.** {*;}
-dontwarn javax.naming.**

# Classi che ci sono solo fuori da Android.
-dontwarn java.nio.file.*
-dontwarn org.codehaus.mojo.animal_sniffer.IgnoreJRERequirement
-dontwarn okio.**
