# pagescan

Offline Android document scanner. It finds the page in a photo, lets you fix
the corners and curled edges, flattens the page, keeps your documents on the
phone, and exports them as a PDF or as images.

It runs on Android only. Package id: `com.pagescan.pagescan`. It has no accounts
and no cloud, and the release build cannot reach the network: its manifest
declares no `INTERNET` permission, and a test enforces that (see Permissions).

## Using the app

1. **Library.** The start screen lists your documents, newest first. Tap
   **Scan a page** to take a photo, or **Or import a photo from your gallery**.
   Tap a document to open it; long-press it to rename or delete it.
2. **Camera.** Point the camera at the page. The outline shows when a page is
   found. **One page** saves after one photo; **Many pages** keeps the camera
   open for more, and **Done** edits them one after another. The close button,
   or Android back, leaves the camera; with photos taken in Many pages it first
   asks "Discard N photos?", and **Keep** stays on the camera.
3. **Corners.** The app looks for the page and shows the corners it found
   ("Edges found for you"), or a default outline when it finds none. Drag the
   corners onto the page. Tap a side to add a handle and drag it to follow a
   curled edge. **Find edges again** repeats the search. Pick the page size,
   then tap **Flatten page**. **Retake** goes back to the camera. Back from
   the editor with more photos waiting asks the same question first.
4. **Document.** The flattened pages show in a grid, three to a row. Tap a
   page to filter, turn, retake or delete it, and hold and drag to reorder.
   **Add page** adds a page after the selected one. **Corners** opens the
   original photo again to redo the outline. **Finish** deletes the original
   photos to save space; after that the corners cannot be redone.
5. **Review and export.** Choose **Share PDF** or **Share images**, the file
   name and the page size, then send it through the Android share sheet, or
   tap **Save** to put it in Downloads.
6. **Done.** **Share again** reopens the share sheet, **Scan something else**
   starts a new document, **Back to your scans** returns to the library.

The app runs in portrait only.

## Where things are stored

- Documents live in the app support directory (`files/documents`): one
  manifest per document, the flat pages and, until **Finish**, the original
  photos. They survive a restart. Files no document refers to are deleted at
  the next start.
- Page previews and export files are in the app cache (`cache/previews`,
  `cache/export-previews` and the exporter's folder). Android may clear them;
  the app rebuilds them.
- A copy saved with **Save** goes to the public Downloads folder.
- The first version kept photos in `files/photos` and `files/pages`. The app
  deletes those folders at start.

## Permissions

Measured with `aapt2 dump permissions` on the debug APK: `INTERNET`, `CAMERA`,
`WRITE_EXTERNAL_STORAGE` (maxSdk 28), `READ_EXTERNAL_STORAGE`,
`ACCESS_NETWORK_STATE`, and the app's own `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`.
`INTERNET` is added by the debug build for the Flutter tooling; the main
manifest does not declare it, and `test/android_manifest_test.dart` keeps it
out. The release APK was not measured for this version.

## Build

Requires Flutter 3.41 or newer and the Android SDK. `tool/flutter.sh` finds
Flutter through `FLUTTER_ROOT`, then `PATH`, then `~/flutter`.

```sh
tool/flutter.sh pub get
tool/flutter.sh build apk --debug     # build/app/outputs/flutter-apk/app-debug.apk
tool/flutter.sh build apk --release   # build/app/outputs/flutter-apk/app-release.apk
```

The release build is signed with the debug key until a release key is set up.

The debug APK measured 195,853,732 bytes. It holds three ABIs, each with the
OpenCV library `libdartcv.so`: arm64-v8a, armeabi-v7a and x86_64. The first
build compiles OpenCV from source for each ABI; on the build machine it took
30 minutes.

## Test

```sh
tool/flutter.sh test                  # every unit and widget test
tool/flutter.sh test test/app         # the whole app on fakes: navigation, saving, export, restart
```

Every commit runs these hooks through pre-commit: whitespace and YAML hygiene,
`dart format`, `flutter analyze --fatal-infos` and `flutter test`.

```sh
pre-commit install            # once per clone
pre-commit run --all-files    # run every gate by hand
```

## Install on a device

Enable USB debugging on the phone, connect it, then run:

```sh
adb devices                   # lists phones and running emulators
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

`flutter install` uninstalls the existing app first, which deletes every
stored document. `adb install -r` keeps them.

## Known limits

- Tested on an Android 14 x86_64 emulator only, never on a real phone. A cold
  start of the debug build showed the library after about 12.5 s, measured
  twice on a heavily loaded host.
- On the first frame the empty library logs "BoxConstraints has a negative
  minimum height" once; the screen then draws normally.
- Automatic page detection was tuned on synthetic images and has seen few real
  photos. When it finds no page it shows a default outline to drag.
- App errors go to the device log only; there is no crash report.
- Dependency versions are held back by the Dart 3.11 that ships with Flutter
  3.41.2: `image` 4.10.x, `pdf` 3.12, `camera` 0.12.0.
