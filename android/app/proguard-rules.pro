# Keep Flutter/Firebase defaults; add app-specific rules here.
-keep class io.flutter.** { *; }
-dontwarn com.google.android.play.core.**

# flutter_local_notifications (needed in release builds: notification actions such as "Mark as read")
-keep class com.dexterous.** { *; }
-keepattributes *Annotation*
-keepattributes Signature
-keep class * extends com.google.gson.reflect.TypeToken
-keep class com.google.gson.** { *; }
-dontwarn com.google.gson.**
