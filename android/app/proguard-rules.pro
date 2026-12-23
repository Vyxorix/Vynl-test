# Keep Flutter wrapper and native entry points intact under R8 shrinking.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class com.vyxorix.vynl.** { *; }

# Flutter embedding optionally references Google Play Core deferred components.
-dontwarn com.google.android.play.core.**
