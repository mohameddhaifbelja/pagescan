# pagescan

Offline Android document scanner: adjustable corners, fixed page size, PDF export.

It runs on Android only (tested target: Pixel 7, Android 14 to 16). It has no
accounts, no cloud and no network access: the release manifest declares no
`INTERNET` permission, and a test enforces that.

## Build

Requires Flutter 3.41 or newer and the Android SDK.

```sh
flutter pub get
flutter build apk --debug     # build/app/outputs/flutter-apk/app-debug.apk
flutter build apk --release   # build/app/outputs/flutter-apk/app-release.apk
```

The release build is signed with the debug key until a release key is set up.

## Gates

Every commit runs these hooks through pre-commit: whitespace and YAML hygiene,
`dart format`, `flutter analyze --fatal-infos` and `flutter test`.

```sh
pre-commit install            # once per clone
pre-commit run --all-files    # run every gate by hand
```

The hooks call `tool/flutter.sh`, which finds Flutter through `FLUTTER_ROOT`,
then `PATH`, then `~/flutter`, so they work when Flutter is not on `PATH`.

## Install on a device

Enable USB debugging on the phone, connect it, then run:

```sh
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

`flutter install` does the same for the release APK.
