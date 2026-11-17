# pagescan

Offline Android document scanner. It finds the page in a photo, lets you fix
the corners and curled edges, flattens the page, keeps your documents on the
phone, and exports them as a PDF or as images.

It runs on Android only. Package id: `com.pagescan.pagescan`. It has no accounts
and no cloud, and the release build cannot reach the network: its manifest
declares no `INTERNET` permission, and a test enforces that (see Permissions).

## Using the app

1. **Library.** The start screen lists your documents under **Recent**,
   newest first, each with a preview of its first page, its date and its
   page count. **Search by name** filters the list. Tap **Scan a
   page** to take a photo, or **Import** (with no documents yet: **Or import
   a photo from your gallery**). Tap a document to open it; long-press it to
   rename or delete it.
2. **Camera.** Point the camera at the page. The outline shows as soon as a page is
   found and stays through misses shorter than half a second. It is drawn
   straight and steadied: small shifts are smoothed, and a different region
   replaces it only after three detections in a row. **One page** saves after one photo; **Many pages** keeps the camera
   open for more, and **Done** edits them one after another. The first time,
   Android asks for camera access. The shutter shows a busy state until the
   photo is taken; a second tap then takes no second photo. The flash button
   cycles off, auto and on; the gallery button imports a photo instead. The
   close button, or Android back, leaves the camera; with photos taken that
   are not pages yet it first asks "Discard N photos?", and **Keep** stays on
   the camera. Without camera access the screen says so and offers **Retry**
   and **Import a photo instead**.
3. **Corners.** The app looks for the page and shows the corners it found
   ("Edges found for you"), or a default outline when it finds none. Drag the
   corners onto the page. Every side shows a handle in its middle. Drag it,
   or tap the side away from it, to add a handle there; a side takes up to
   three, and a double tap on a side handle removes it. Drag the handles to
   follow a curled edge. **Find edges again** repeats the search. When it
   finds a page, the corners and side handles are replaced by the found
   ones. When it finds none, your corners and handles stay and "No page
   found. Drag the corners yourself." shows. If you moved a handle while it
   searched, your changes stay and the message reads "Kept your changes."
   Pick the page size
   (**Auto**, **A4**, **Letter** or **Custom**), then tap **Flatten page**; a
   photo too large to flatten says so, and **Retake** goes back to the
   camera. Back from the editor asks first when it would drop a photo taken
   in Many pages, even the last one, or more than one photo; a One page shot
   or a gallery import goes back to where the scan started (library or
   document) without asking.
4. **Document.** Back leads to the library. The flattened pages show one below
   the other, each as wide as the screen (up to 600 dp) at its own shape,
   numbered "2 / 5". **Style**, under the name, opens a sheet
   with **Original**, **Enhance**, **Gray** and **B&W**. Enhance evens out
   the light, makes the paper the same plain white on every page, sharpens
   the text and clears a thin dark strip of desk or shadow along an edge;
   photos, stamps and highlights keep their colours on white or evenly tinted
   paper. Coloured paper comes out white, and so does a tint that covers most
   of the page, such as a shaded form or a page that is one photo. A dark
   band that starts at a corner but does not span the whole side, a short
   photo strip from a corner, or a rule on the very edge with text touching
   it looks like a strip of desk and is whitened. The style you pick
   is saved for every page, pages added, retaken or imported later take it,
   and the preview, the library tile and the export all show it (see
   [Page styles](#page-styles)). While the
   pages are drawn in the new style, "Applying B&W to 3 pages" shows with a
   progress bar; a page that cannot be drawn is counted in "Could not show
   1 page with B&W.", and a style that cannot be saved leaves every page as
   it was. A document saved before this version, whose pages have different
   filters, keeps them until you pick a style. Tap a page to select it and show
   its tools (**Corners**, **Retake**, **Turn left**, **Turn right**,
   **Add after**, **Delete**) under the pages; tap it again or beside it to
   unselect. Double-tap a page to see it full screen and pinch it up to 5x;
   **Close** or back returns to the same place in the list. After you add
   or retake a page, or redo its corners, the list scrolls to it and selects
   it, so its tools show; a style or a turn leaves the list where it was.
   **Undo** in the message, which shows above the tools and leaves **Add
   page** free at the end of the list, brings a deleted page back.
   **Reorder** (two pages or more) shows the pages as a grid: hold and drag
   one to move it, then tap **Done** or back. **Add page** under the last
   page adds a page at the end, and **Add after** adds one after the
   selected page.
   **Corners** opens the original photo again to redo the outline. The pencil
   button renames the document. When you leave the document (back to the
   library, or **Back to your scans** or **Scan something else** after an
   export), the app deletes its original photos to save space. The pages
   stay, but their corners can no longer be redone; **Corners** then says
   "Corners can be adjusted until you leave the document." A page you add or
   retake later keeps its photo until you leave. Going to the camera, the
   corner editor or the export screen and back is not leaving.
5. **Review and export.** Swipe through the pages as they will be exported;
   dots show where you are ("Page 3 of 24" past 12 pages). Choose **Share
   PDF** or **Share images**, the file name and the page size, then send it
   through the Android share sheet, or tap **Save** to put it in Downloads.
   The bottom bar then shows "Getting ready", "Preparing page N of M" and
   **Cancel**, then "Opening the share sheet" or "Saving to Downloads". The
   file name is cut to 60 characters and anything but letters, digits,
   spaces, dots, dashes and underscores becomes `_`. A second **Save** of a
   name got " (1)" and a third " (2)"; Android's Downloads store adds that,
   not the app. Back returns to the document, but not while the export
   runs.
6. **Done.** It shows once a share target is chosen or the file is saved;
   closing the share sheet without a target stays on the export screen.
   **Share again** reopens the share sheet, **Scan something else** starts a
   new document, **Back to your scans** returns to the library, and Android
   back returns to the document.

The app runs in portrait only.

## Where things are stored

- Documents live in the app support directory (`files/documents/<id>`): a
  `manifest.json`, the flat pages (`flat-*.jpg`), a smaller copy of each
  beside it (`flat-*.jpg.preview.jpg`, longest side 1600 px) and, while you
  are in the document, the original photos (`original-*.jpg`). They survive a
  restart. Files no document refers to are deleted at the next start, and so
  are original photos left behind when the app was closed inside a
  document.
- The app cache holds what can be rebuilt, each folder empty until used:
  `cache/previews` (pages shown in a style or turned),
  `cache/library-previews` (library tiles of such pages),
  `cache/export-previews` (the export screen's pages) and `cache/export-work`
  and `cache/exports` (files being shared). Android may clear them.
- A copy saved with **Save** goes to the public Downloads folder.
- The first version kept photos in `files/photos` and `files/pages`. The app
  deletes those folders at start.

## What is logged

Errors go to the device log (`adb logcat`) only. The app shell (`lib/app`),
the camera, the export screens, the document store, the library and the
uncaught-error handler log an error's type with its OS error number, platform
code or flatten reason; uncaught errors also log their stack. Debug builds
print the full Flutter error report as well. No line prints a file path or a
document's name.

Native libraries log under the app's process too. OpenCV prints `cv::error()`
lines at start (3 observed: "could not open directory ...
base.apk!/lib/x86_64", which also print a path of the build machine).
CameraX logs camera errors (one `ERROR_CAMERA_OPEN_TIMEOUT` observed; the
camera recovered and showed after 14.6 s).

## Permissions

`aapt2 dump permissions` on the release APK built from `b0c157f`
(89,802,719 bytes) lists `CAMERA`, `WRITE_EXTERNAL_STORAGE` (maxSdk 28),
`READ_EXTERNAL_STORAGE`, `ACCESS_NETWORK_STATE` and the app's own
`DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`; no `INTERNET`, no
`RECORD_AUDIO`. The debug APK of the same commit (222,375,394 bytes) adds
`INTERNET`, which the debug build gets for the Flutter tooling. The main
manifest does not declare it, and `test/android_manifest_test.dart` keeps it
out.

## Build

Requires Flutter 3.41 or newer and the Android SDK. `tool/flutter.sh` finds
Flutter through `FLUTTER_ROOT`, then `PATH`, then `~/flutter`.

```sh
tool/flutter.sh pub get
tool/flutter.sh build apk --debug     # build/app/outputs/flutter-apk/app-debug.apk
tool/flutter.sh build apk --release   # build/app/outputs/flutter-apk/app-release.apk
```

The release build is signed with the debug key until a release key is set up.

Built from `b0c157f`, the debug APK measured 222,375,394 bytes and the
release APK 89,802,719 bytes. The debug APK holds three ABIs, each with the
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
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Both builds are signed with the debug key (`android/app/build.gradle.kts`),
so one can be installed over the other with `adb install -r`.
`adb uninstall com.pagescan.pagescan` removes the app and every stored
document.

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

When no traced boundary qualifies, a line search takes over:
`page_lines.dart` finds line segments (OpenCV LSD at 512 px, the 30 longest
after joining), and `quad_search.dart` builds four-sided shapes from
near-parallel line pairs and the image edges and keeps the one whose sides
separate two colours best. A shape under a tenth of the image, or with a
corner outside 45 to 135 degrees, is dropped. Photos are read in colour;
live frames use the brightness plane only.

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

Add `--dart-define=frames=true` to run each photo as a live camera frame.

It prints PASS or FAIL per photo with the worst corner miss in pixels, then
the hit rate and how many photos got a wrong page (a page off by more than the
tolerance, or one found where there is none), and fails below the 90% bar. `test/detect/fixtures/eval/` is a
three-photo example.

## Page styles

`lib/flatten/page_render.dart` draws a flat page in its style.

- **Original** is the page as flattened.
- **Enhance** divides out the light, whitens the paper and keeps the colours.
- **Gray** is plain grayscale.
- **B&W** (`black_white.dart`) is one gray channel. It divides out the light
  as Enhance does, then again against the paper around each pixel, so a hard
  shadow goes white too. The page's own ink level (its darkest 2%) becomes
  black and its paper level white on a steep curve, so letter edges and faint
  pencil keep soft grays. Small isolated specks on the paper are cleared.
  Solid dark areas stay dark; a photo is washed out, and a page of light text
  on dark paper comes out blank.

### Measuring them on real photos

Use a `truth.json` like the detector's (photos without `corners` are left
out), then run:

```sh
tool/flutter.sh test tool/filter_eval_test.dart --dart-define=truth=/abs/path/truth.json --dart-define=out=/abs/outdir
```

Each photo is flattened with its truth corners as the app does it, shrunk to
1600 px like the preview (`--dart-define=max=0` keeps the full size), and
drawn in every style, plus the old hard-threshold B&W (`oldBlackWhite`, kept
only in the tool for comparison; it is slower than the code it replaced, so
its **ms** is no measure of the old speed). `--dart-define=limit=N` stops after N
photos. With `out`, which must be outside the repo, the first 10 photos
(`--dart-define=sheets=N`) each get a JPEG sheet: Original, old B&W, new B&W.
It prints one line per photo, numbered, then the mean of each number per
style:

- **paper**: the median of the brightest half of the pixels; higher is a
  brighter page.
- **even**: how far apart the paper levels of a 16 x 16 grid of cells are
  (90th minus 10th percentile); lower is more even. A dark area kept dark
  also raises it.
- **specks**: dark blobs (below 128) that fit in a square 1/400 of the page
  wide with no other dark pixel within 1/100 of the page, per megapixel.
  B&W clears exactly these, so it scores near 0 by design.
- **mid**: the share of pixels neither near black (32 or less) nor near white
  (224 or more); for B&W, above 0 means soft letter edges.
- **ms**: the time to draw the style; the summary gives the median.

## Known limits

- Tested on an Android 14 x86_64 emulator only, never on a real phone.
  Cold start, from end-to-end run 2 on the release build of `b0c157f` on
  that emulator with `adb shell am start -W` (TotalTime): 6447 ms from a
  fresh install to the empty library (one run) and 6001 ms to a library of
  2 documents after a force-stop (one run).
- On the export screen the first preview appeared 1.8 to 5.4 s after the
  tap (3 pages, one run).
- Light screens show dark-grey status bar icons on a grey band at 4.48:1
  contrast, measured from screenshots; it is the weakest of the bars.
- `test/store/file_document_store_test.dart` "a page written while a sweep
  runs survives it" sits near the 30 s test timeout under load: the file took
  14 to 31 s alone and timed out in 1 of 2 full-suite runs on 2026-11-15.
- Flattening on that emulator, from tapping **Flatten page** to the
  document (screen polled every few seconds), took 6.9 to 10.7 s for a
  camera photo, 15.0 to 17.4 s for a retaken page and 80.6 to 84.0 s for a
  3000 x 4000 imported photo.
- Automatic page detection is right on about half of real photos. On 300
  public photos with marked corners (tuning set, `3de2dfa`) it found the page
  on 142 (47.3%) and a wrong outline on 135; as live frames, 127 (42.3%) and
  145. A held-out 200 gave 91 (45.5%) on an earlier commit of the
  same detector. It misses most on
  stacked sheets, hand-held curved pages and pages with a printed box. When
  it finds no page it shows a default outline to drag.
- The steadied live outline has not been tried with a real camera feed.
- There is no crash report; see What is logged.
- Dependency versions are held back by the Dart 3.11 that ships with Flutter
  3.41.2: `image` 4.10.x, `pdf` 3.12, `camera` 0.12.0.
- B&W erases a mark smaller than about 1/400 of the page that has no other ink
  within 1/100 of the page, such as a lone dash in a table cell.
- B&W washes out a photo and blanks a page of light text on dark paper; only
  solid dark areas survive.
