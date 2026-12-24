# Keep Flutter wrapper and native entry points intact under R8 shrinking.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class com.vyxorix.vynl.** { *; }

# Keep audio_service, just_audio, and AndroidX Media3/ExoPlayer runtime classes.
-keep class com.ryanheise.audioservice.** { *; }
-keep class com.ryanheise.just_audio.** { *; }
-dontwarn com.ryanheise.just_audio.**
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.**
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod

# Flutter embedding optionally references Google Play Core deferred components.
-dontwarn com.google.android.play.core.**
