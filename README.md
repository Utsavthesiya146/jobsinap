# JobsinAP Mobile App (Android & iOS)

Official Flutter mobile wrapper for **https://jobsinap.com/** — keeps sessions, job listings, applications, and employer dashboards live-synced with the website while providing native mobile UX.

## App Details
- **App Name:** JobsinAP
- **Bundle / Package ID:** `com.jobsinap.app`
- **Live Sync URL:** `https://jobsinap.com/`
- **Version:** `1.0.0+6` (`versionCode: 6`, `versionName: 1.0.0`)

## Features
- Real-time session & cookie sync with `https://jobsinap.com/`
- Permanent login persistence via encrypted storage (`flutter_secure_storage`) with automatic silent session renewal for both Candidate and Recruiter accounts
- Clean full-screen mobile UX with properly spaced floating 5-button glass tabbar and readable website footer (`Copyright © 2026 by Hostingbaba All Rights Reserved.`)
- Branded splash screen & adaptive app icons (Android + iOS App Store ready)
- iOS swipe-back & Android hardware back-button history navigation
- Offline / error detection screen with automatic reconnect retry
- Native file upload (`<input type="file">`) & external app routing for `tel:`, `mailto:`, `sms:`, WhatsApp, external links, and document downloads (`.pdf`, `.docx`, etc.)
- Android App Links intent filter configured for `https://jobsinap.com`

## Android Play Store Build (`.apk` & `.aab`)
Release signing is configured via `android/key.properties` and `android/app/upload-keystore.jks`:
- **Keystore:** `android/app/upload-keystore.jks`
- **Alias:** `upload`
- **Important:** Back up `android/app/upload-keystore.jks` and `android/key.properties` safely — Google Play requires the same upload key for all future app updates.

Build commands:
```bash
flutter build apk --release
flutter build appbundle --release
```

Outputs:
- APK: `build/app/outputs/flutter-apk/app-release.apk`
- AAB (Play Store): `build/app/outputs/bundle/release/app-release.aab`

## iOS App Store Build (`.ipa`)
All iOS App Store configuration is ready in `ios/` (`Info.plist`, `Runner.xcodeproj`, `AppIcon.appiconset`, `LaunchImage`, `ITSAppUsesNonExemptEncryption=false`, camera/photo library usage strings, `com.jobsinap.app` bundle ID, iOS 15.0 deployment target).

Because Apple requires macOS + Xcode to compile and sign iOS binaries, run these commands on a Mac (or CI such as Codemagic / Xcode Cloud):
```bash
flutter pub get
flutter build ipa --release
```
Then upload the generated `.ipa` via **Xcode Organizer** or **Transporter** to App Store Connect.
