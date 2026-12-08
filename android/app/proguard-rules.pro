# Preserve ML Kit & ComponentDiscovery registrars for mobile_scanner in release builds
-keep class com.google.mlkit.** { *; }
-keepclassmembers class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-keep class * extends com.google.firebase.components.ComponentRegistrar {
    <init>(...);
}
-keep class dev.steenbakker.mobile_scanner.** { *; }
-keep class androidx.camera.** { *; }
