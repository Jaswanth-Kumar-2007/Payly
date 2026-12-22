# apk/

Local folder for release builds (`payly.apk`). APK files are git-ignored: publish them on
GitHub **Releases** instead of committing them.

Build with `flutter build apk --release`, then copy
`build/app/outputs/flutter-apk/app-release.apk` here as `payly.apk`.
