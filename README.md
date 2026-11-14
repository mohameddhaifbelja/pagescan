# pagescan

Offline Android document scanner. It finds the page in a photo, lets you fix
the corners and curled edges, flattens the page, keeps your documents on the
phone, and exports them as a PDF or as images.

It runs on Android only. Package id: `com.pagescan.pagescan`. It has no accounts
and no cloud, and the release build cannot reach the network: its manifest
declares no `INTERNET` permission, and a test enforces that (see Permissions).

## Using the app

1. **Library.** The start screen lists your documents, newest first, each
   with a preview of its first page and a **Draft** or **Finished** badge.
   The newest draft sits on top in a **Continue your draft** card. **Search
   by name** filters the list. Tap **Scan a page** to take a photo, or
   **Import** (with no documents yet: **Or import a photo from your
   gallery**). Tap a document to open it; long-press it to rename or delete
   it.
2. **Camera.** Point the camera at the page. The outline shows when a page is
   found. **One page** saves after one photo; **Many pages** keeps the camera
   open for more, and **Done** edits them one after another. The flash button
   cycles off, auto and on; the gallery button imports a photo instead. The
   close button, or Android back, leaves the camera; with photos taken that
   are not pages yet it first asks "Discard N photos?", and **Keep** stays on
   the camera. Without camera access the screen says so and offers **Retry**
   and **Import a photo instead**.
3. **Corners.** The app looks for the page and shows the corners it found
   ("Edges found for you"), or a default outline when it finds none. Drag the
   corners onto the page. Tap a side to add a handle and drag it to follow a
   curled edge. **Find edges again** repeats the search. Pick the page size
   (**Auto**, **A4**, **Letter** or **Custom**), then tap **Flatten page**; a
   photo too large to flatten says so, and **Retake** goes back to the
   camera. Back from the editor asks first when it would drop a photo taken
   in Many pages, even the last one, or more than one photo; a One page shot
   or a gallery import goes back to where the scan started (library or
   document) without asking.
4. **Document.** The flattened pages show in a grid, three to a row. Tap a
   page to filter it (**Original**, **Enhance**, **Gray**, **B&W**), turn,
   retake or delete it; **Undo** in the message brings a deleted page back.
   Hold and drag to reorder. **Add page** adds a page after the selected one.
   **Corners** opens the original photo again to redo the outline. The pencil
   button renames the document. **Finish** asks first, then deletes the
   original photos to save space; after that the corners cannot be redone and
   the badge reads **Finished**.
5. **Review and export.** Choose **Share PDF** or **Share images**, the file
   name and the page size, then send it through the Android share sheet, or
   tap **Save** to put it in Downloads. Back returns to the document.
6. **Done.** It shows once a share target is chosen or the file is saved;
   closing the share sheet without a target stays on the export screen.
   **Share again** reopens the share sheet, **Scan something else** starts a
   new document, **Back to your scans** returns to the library, and Android
   back returns to the document.

The app runs in portrait only.

## Where things are stored

- Documents live in the app support directory (`files/documents/<id>`): a
  `manifest.json`, the flat pages (`flat-*.jpg`), a smaller copy of each
  beside it (`flat-*.jpg.preview.jpg`, longest side 1600 px) and, until
  **Finish**, the original photos (`original-*.jpg`). They survive a
  restart. Files no document refers to are deleted at the next start.
- The app cache holds what can be rebuilt, each folder empty until used:
  `cache/previews` (pages shown with a filter or turned),
  `cache/library-previews` (library tiles of such pages),
  `cache/export-previews` (the export screen's pages) and `cache/export-work`
  and `cache/exports` (files being shared). Android may clear them.
- A copy saved with **Save** goes to the public Downloads folder.
- The first version kept photos in `files/photos` and `files/pages`. The app
  deletes those folders at start.

## What is logged

Errors go to the device log (`adb logcat`) only. The app shell (`lib/app`)
and the uncaught-error handler log an error's type with its OS error number,
platform code or flatten reason; uncaught errors also log their stack. Debug
builds print the full Flutter error report as well.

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

## Page detector

`OpenCvPageDetector` (`lib/detect/`) finds the page with `opencv_dart` 2.2.2
(OpenCV 4.13, imgproc and imgcodecs only). OpenCV calls stay in
`cv_trace.dart`: decode at reduced size, median blur, Canny at two threshold
pairs, dilate, contours. The decisions are plain Dart and unit-tested:
`page_fit.dart` scores each traced boundary (area, corner angles, edge pixels
along each side against clutter beside it, at most one side on the frame
border) and returns null when nothing qualifies; `side_fit.dart` adds one to
three control points to a side that bows. Calls run on a background isolate.

The package compiles OpenCV from source on the first build of each target,
including the Linux host build that `flutter test` needs. Measured on this
laptop: first arm64 release build 912 s, rebuild 47 s; first host test run
about 18 minutes. `libdartcv.so` adds 11.5 MB to the arm64 APK.

dartcv4 2.2.2 has the use-after-free of opencv_dart issue #464 (fixed on its
main branch, not yet released). `cv_trace.dart` avoids the affected calls
(`GaussianBlur`, `resize`, `getStructuringElement`) and holds the struct
arguments it passes to `dilate` until the call returns. Upgrade once a
release carries the fix. Until then `pubspec.yaml` pins `opencv_dart` to
exactly 2.2.2.

A candidate lying well inside another replaces it, a white page on a light
desk that is itself fully in frame, when all of these hold:

- it covers at least 0.215 of the frame (about a fifth), so a sticky note, a
  table, a receipt or a sunlit patch smaller than that never wins;
- every one of its sides is at least 30 grey levels brighter within than
  without;
- within it is at least 30 grey levels brighter than the strip just inside the
  second-darkest side of the outer outline, so one shadowed paper side or one
  bright object along a desk side does not decide it.

Measured on synthetic scenes of 40 each (photo / live frame), paper with a
printed border band gives the paper in 33/32 single-band and 31/30 double-band
scenes, 39/38 and 34/35 with one paper side in shadow. The misses are bands
at, or within about 0.02 of the width of, the paper edge. A page with a dark
ruled box and one side in shadow gives the page in 29/39.

Known limits. The first eight come from synthetic scenes, and a test asserts
each one as it stands:

- A bright object covering about a fifth of the frame or more, lying on a
  darker page (a receipt on a kraft envelope), is taken for the page. Nothing
  measured separates it from a page on a desk.
- With the whole desk in frame, the desk outline is returned for a page less
  than 30 grey levels brighter than the desk, a page darker than the desk, a
  page covering 85% of the desk, and a page smaller than about a fifth of the
  frame.
- A wide band (0.06 of the width) at the paper edge gives the inside of the
  band on both paths; a 0.03 band there differing from the floor by 20 grey
  levels or more gives the paper. A band 0.015 of the width in gives the
  inside of the band on a live frame, where the photo still finds the paper.
- With the whole desk in frame, bright objects or a white mat along three or
  all four desk sides give the desk.
- A printed border band with two paper sides in shadow (a shadowed corner,
  or opposite sides) gives the inside of the band on both paths.
- A page cut by a frame edge, on a light desk cut by the same edge, gives the
  desk as the frame cuts it.
- A page with a folded (dog-eared) corner gives null.
- Corners are found on the decoded image (about 1000 px tall for a camera
  photo), not refined at full resolution.
- It has not yet seen a real photo or run on a phone.

### Measuring it on real photos

Put the photos in one folder with a `truth.json` beside them:

```json
{
  "tolerance": 0.00587,
  "photos": [
    {"file": "IMG_001.jpg", "width": 3072, "height": 4080,
     "corners": [[412, 380], [2650, 455], [2700, 3720], [350, 3650]]},
    {"file": "IMG_002.jpg", "width": 3072, "height": 4080, "corners": null}
  ]
}
```

`width`, `height` and `corners` are pixels of the photo as it is viewed
(EXIF rotation applied), corners in any order; `null` means the photo shows
no page and passes only when nothing is found. `tolerance` is the largest
corner miss that still passes, as a share of the photo diagonal; left out, it
is 30 px on a 3072 x 4080 photo (0.00587). Then run:

```sh
tool/flutter.sh test tool/eval_photos_test.dart --dart-define=truth=/abs/path/truth.json
```

It prints PASS or FAIL per photo with the worst corner miss in pixels, then
the hit rate and how many photos got a wrong page (a page off by more than the
tolerance, or one found where there is none), and fails below the 90% bar. `test/detect/fixtures/eval/` is a
three-photo example.

## Known limits

- Tested on an Android 14 x86_64 emulator only, never on a real phone.
  Cold start, from end-to-end run 1 on the release build of `dc1fc7d` on
  that emulator with `adb shell am start -W` (TotalTime): the empty library
  showed after 4826, 7434 and 8016 ms (device load average 3 to 4) and a
  library of 3 documents after 12356 ms (one run).
- Flattening on that emulator, from tapping **Flatten page** to the
  document (screen polled every few seconds), took 6.9 to 10.7 s for a
  camera photo, 15.0 to 17.4 s for a retaken page and 80.6 to 84.0 s for a
  3000 x 4000 imported photo.
- Automatic page detection was tuned on synthetic images and has seen few real
  photos. When it finds no page it shows a default outline to drag.
- There is no crash report; see What is logged.
- Dependency versions are held back by the Dart 3.11 that ships with Flutter
  3.41.2: `image` 4.10.x, `pdf` 3.12, `camera` 0.12.0.
