# Play Store listing

**App name** (30 characters at most): Docscan: scan pages to PDF

**Short description** (80 at most): Scan paper into clean, flat PDFs. Offline, no account, no ads.

**Full description:**

Docscan turns a photo of a page into a clean, flat document.

- Finds the page in the photo; drag the corners if it is off
- Flattens curled and tilted pages, with handles for curved edges
- Page styles: Original, Enhanced, Grey, Black & white
- Many pages per document: add, retake, turn, reorder, delete
- Export as a PDF or as images, share it or save it to Downloads
- Your library stays on the phone, with search and rename

Docscan works offline. It has no account, no ads and no tracking, and it
cannot use the internet.

**Category:** Productivity

**Data safety form:** no data collected, no data shared.

**Build the bundle:**

    DOCSCAN_KEY_PROPERTIES=<path to key.properties> tool/flutter.sh build appbundle --release

Without that variable a release build is signed with the debug key and Play
rejects it. Raise the number after `+` in `pubspec.yaml` for every upload.
