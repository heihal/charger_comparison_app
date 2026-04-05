# Latausväylä

Latausväylä is a Flutter app for finding EV charging stations in Finland. It uses live charging-network data, location-aware search, map clustering, and a lightweight settings layer for a mobile-first experience.

## Features

- Real-time EV charging station data from the Digitraffic AFIR API
- Open Charge Map as a fallback source when AFIR has no results
- Map view with clustered station markers
- Current location lookup and place search
- Station filtering and charging-connector details
- Finnish and English localization support
- Theme and app settings persistence
- Premium/subscription state stored locally for app logic

## Tech Stack

- Flutter / Dart
- Provider for state management
- flutter_map for mapping
- geolocator for device location
- http for API calls
- shared_preferences for local settings and subscription state
- flutter_svg for charging-connector icons
- flutter_dotenv for loading local API keys from `.env`

## Project Structure

- lib/screens: UI screens for home, map, premium, and settings
- lib/providers: app state and subscription state
- lib/services: charging, location, and subscription services
- assets/icons: connector SVG assets used in the map UI

## Prerequisites

- Flutter SDK 3.41+ or compatible stable release
- Android SDK installed for Android builds
- VS Code or Android Studio recommended

## Setup

1. Install dependencies:

   ```bash
   flutter pub get
   ```

2. Optional: copy `.env.example` to `.env` if you want to keep local environment values alongside the sample configuration.

   The app reads `OPENCHARGING_API_KEY` from `.env` so it can query Open Charge Map as a fallback source.

3. For Android debugging, allow location permissions on the device or emulator.

## Run

Run the app in Chrome for fast development:

```bash
flutter run -d chrome
```

Run on Android once a device or emulator is available:

```bash
flutter run -d android
```

## Build Android APK

Create a release APK with:

```bash
flutter build apk --release
```

The output APK will be placed under `build/app/outputs/flutter-apk/`.

If you want to publish to Google Play, configure your own release signing before shipping.

## Assets

The app includes these charger connector icons under `assets/icons/`:

- `ccs.svg`
- `chademo.svg`
- `type2.svg`

These are used by the map UI to show connector types.

## Android Configuration

- The Android app label is set to `Latausväylä`
- Location permissions are declared in the Android manifest
- The app uses a custom Android launcher icon

## Licensing & Attribution

- OpenStreetMap tiles are used for the default basemap and must be attributed according to OpenStreetMap and tile provider terms.
- AFIR / Digitraffic data is used under Fintraffic/Digitraffic terms and attribution requirements.
- Open Charge Map data is used under Open Charge Map terms, including the project terms of use and data licensing notes.
- If you publish the app, keep the on-screen attribution visible where required by the underlying tile or data provider.

## Notes

- The app falls back to mock charging-station data if the live API returns no results or an error.
- The UI supports both Finnish and English locales.
- If Android debugging does not work, verify that the Android SDK is installed and detected by Flutter.