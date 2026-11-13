# Design

The seven files in `mockups/` are the approved visual spec for pagescan v2. Each is a static
390x844 HTML screen with inline styles. Screens in the app match them; the shared tokens and
widgets in `lib/ui/theme/` and `lib/ui/widgets/` carry their values.

| File | Screen |
| --- | --- |
| `Main.dc.html` | Library: search, "pick up where you left off" card, recent documents |
| `Empty.dc.html` | Library with no documents yet |
| `Camera.dc.html` | Camera with the live page outline (dark) |
| `Editor.dc.html` | Corner and edge editor with page-size chips (dark) |
| `Workspace.dc.html` | Document workspace: page grid, filter chips, page tools |
| `Export.dc.html` | Review pages, name the file, export |
| `Done.dc.html` | Export finished |

## Tokens

Font: Plus Jakarta Sans, bundled in `assets/fonts/` (OFL), weights 500 and 700 only.

| Token | Value |
| --- | --- |
| Ground | `#F4F5F7` |
| Surface | `#FFFFFF` |
| Ink | `#101319`; text at 100%, 80% (body), 64% (muted) |
| Ink tint | ink at 6% (light icon buttons, idle chips) |
| Accent | `#2459E0` |
| Accent tint | accent at 6%, with a 1px inner border of accent at 8% |
| Danger | `#B3261E` |
| Dark ground | `#0C0E12` |
| On-dark surface | white at 8% |
| On-dark text | white at 100%, 80% (body), 72% (muted) |
| Outline | `#7AA2FF` (detected page edges) |
| Type | 12, 14, 16, 28 (28 has -0.5 letter spacing) |
| Spacing | 4, 8, 12, 16, 24, 32 |
| Radii | 12, 16, 24 |
| Card shadow | `0 4 16` accent at 6% |
| Raised shadow | `0 16 32` accent at 12% |
| Primary glow | `0 12 24` accent at 32%, plus a 1px white-32% top highlight |
