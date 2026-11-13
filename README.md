# pagescan

Offline Android document scanner: adjustable corners, fixed page size, PDF export.

It runs on Android only. Package id: `com.pagescan.pagescan`. It has no accounts
and no cloud, and the release build cannot reach the network: its manifest
declares no `INTERNET` permission, and a test enforces that (see Permissions).

## Using the app

1. Tap **Scan**, aim the camera at the page and tap the shutter. The close
   button at the top left, or Android back, returns to the page list.
2. Adjust the corners. The app guesses them; drag each handle onto a page
   corner. A magnifier shows the area under your finger while you drag. If the
   corners cross, Confirm turns off and a short message says why. **Retake**
   drops the photo.
3. Choose the page size: A4, Letter, or Custom (width and height in mm, 1 to
   1000). A document has one page size. Choosing another one re-renders every
   earlier page at the new size.
4. Choose a filter (Color, Gray, B&W) and tap **Confirm**.
5. On the page list, drag a page to reorder it. Delete a page with its bin
   icon; **Undo** in the message brings it back for a few seconds.
6. Tap the PDF icon to export. Pick the JPEG quality (10 to 100, default 80)
   and the file name. Characters that are not safe in a file name become `_`;
   the cleaned name shows under the field. The app refuses to overwrite an
   existing PDF of the same name. After saving it opens the Android share
   sheet.

The app runs in portrait only.

## Where things are stored

- The document (the page list) lives in memory only. It is lost when the app
  is closed or killed. Android back on a page list with pages asks
  "Discard N pages?" first; back on an empty list closes the app at once.
- Working photos and rendered pages are in the app support directory
  (`files/photos`, `files/pages`). A deleted page's files are removed once its
  Undo is gone. Anything left over is deleted at the next start.
- Exported PDFs are in the app's private documents directory. Other apps
  cannot see it; the only way out is the share sheet.

## Permissions

Measured from the release APK: `CAMERA`, `WRITE_EXTERNAL_STORAGE` (maxSdk 28),
`READ_EXTERNAL_STORAGE` and `ACCESS_NETWORK_STATE`. There is no `INTERNET` and
no `RECORD_AUDIO` in release. The debug build adds `INTERNET`, which the
Flutter tooling needs.

## Build

Requires Flutter 3.41 or newer and the Android SDK.

```sh
flutter pub get
flutter build apk --debug     # build/app/outputs/flutter-apk/app-debug.apk
flutter build apk --release   # build/app/outputs/flutter-apk/app-release.apk
```

The release build is signed with the debug key until a release key is set up.

The release APK measured 55,181,435 bytes. It holds three ABIs: arm64-v8a,
armeabi-v7a and x86_64. `flutter build apk --split-per-abi` builds one smaller
APK per ABI instead (`app-arm64-v8a-release.apk` is the one for a Pixel 7).

## Gates

Every commit runs these hooks through pre-commit: whitespace and YAML hygiene,
`dart format`, `flutter analyze --fatal-infos` and `flutter test`.

```sh
pre-commit install            # once per clone
pre-commit run --all-files    # run every gate by hand
```

The hooks call `tool/flutter.sh`, which finds Flutter through `FLUTTER_ROOT`,
then `PATH`, then `~/flutter`, so they work when Flutter is not on `PATH`.

## On-device test

`integration_test/pipeline_test.dart` runs detection, warping and PDF export on
a device:

```sh
flutter test integration_test -d <device>
```

It replaces `build/app/outputs/flutter-apk/app-debug.apk` with a test build,
installs it on the device, runs it, then uninstalls the app. Uninstalling
deletes the app's data, including every exported PDF. Reinstall the app
afterwards.

## Install on a device

Enable USB debugging on the phone, connect it, then run:

```sh
adb devices                   # lists phones and running emulators
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

`flutter install` installs the release APK, but it uninstalls the existing app
first, which wipes the app's data, including exported PDFs. Add `-d <device>` to either `flutter`
command to choose a device. Emulators work too.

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

- Tested on an Android 14 emulator only, never on a real Pixel 7.
- Automatic corner detection was tuned on synthetic images and has never seen
  a real photo. When it finds no page it shows a default quad to drag.
- A white page on a light-grey desk (darker than the page, lighter than the
  floor around it) may be outlined as the desk (drag the corners onto the
  page), or not found at all (the default quad is shown).
- A page whose edges bow outward by about 3% of their length is found with its
  corners slightly off (measured 0.016 of the image size, beyond the suite's
  0.01 tolerance). Edges bowed 5% to 8% are not found and the default quad is
  shown.
- There are no landscape pages except through a Custom size.
- Dependency versions are held back by the Dart 3.11 that ships with Flutter
  3.41.2: `image` 4.10.x, `pdf` 3.12, `camera` 0.12.0. Because of that `image`
  version, detection decodes the photo at full size.
