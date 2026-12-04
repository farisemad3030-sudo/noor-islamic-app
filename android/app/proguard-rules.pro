# Flutter & Android R8 / ProGuard keep rules for Noor

# Keep Flutter embedding & generated plugin registrants
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**
-ignorewarnings

# Keep Noor native Android entrypoints, receivers, services, widgets, and MethodChannel bridges
-keep class com.faris.noor.MainActivity { *; }
-keep class com.faris.noor.adhan.** { *; }
-keep class com.faris.noor.reminders.** { *; }
-keep class com.faris.noor.widgets.** { *; }
-keep class com.faris.noor.actions.** { *; }
-keep class com.faris.noor.updater.** { *; }

# Keep BatoulApps Adhan calculation library classes used by AlarmStore
-keep class com.batoulapps.adhan.** { *; }

# Keep audio_service / ExoPlayer media notification classes
-keep class com.ryanheise.audioservice.** { *; }
-keep class androidx.media.** { *; }
-keep class androidx.media3.** { *; }
-keep class androidx.core.content.FileProvider { *; }
