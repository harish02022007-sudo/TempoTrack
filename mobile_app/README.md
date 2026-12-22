# TempoTrack — Android Mobile App (Flutter)

> **Phase 1 Status:** Core Dart/Flutter UI scaffold, Material 3 Navy/Blue/Cyan/Teal theme, Tamil & English localization scope, Welcome screen, Login screen, Bottom Navigation shell (Home, Trips, Add Trip, Expenses, More) are ready.

## Prerequisites (Missing on This Machine)
During Phase 1 environment inspection, **Flutter SDK**, **Dart SDK**, and **Android SDK** were not found on this machine (Java JDK 17 is already installed).

## Setup Instructions (Windows)
1. Download the Flutter SDK zip from https://docs.flutter.dev/get-started/install/windows/mobile and extract to `C:\src\flutter`.
2. Add `C:\src\flutter\bin` to your Windows **PATH**.
3. Install **Android Studio** (or Android command-line tools) and install the Android SDK + Platform Tools.
4. Run in PowerShell:
   ```powershell
   flutter doctor
   cd "d:\VsCode\Projects\Tempo Track\mobile_app"
   flutter create . --platforms=android --org in.tempotrack
   flutter pub get
   flutter run
   ```

> **Important:** `flutter create . --platforms=android` generates the `android/` Gradle wrapper without overwriting your existing `lib/` screens.
