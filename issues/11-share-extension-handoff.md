# 11 — Share Extension handoff to main app

**Type:** AFK

## What to build

Implement the full secondary entry point (assuming issue 10 returned go). The
user multi-selects photos in Apple Photos → Share → this app. The lightweight
extension resolves the selected asset identifiers, writes them to the shared App
Group container, and opens the main app via a custom URL scheme. The main app
reads the payload, fetches those `PHAsset`s, and runs the detection engine scoped
to exactly that selection, landing in the existing review flow.

The extension must stay lightweight (no heavy ML) to respect the ~120 MB
extension memory ceiling — all analysis happens in the main app.

## Acceptance criteria

- [ ] Extension activation rule shows it on multi-select of images (and videos) in the Photos share sheet
- [ ] Selected asset identifiers are written to the App Group and the main app is launched via URL scheme
- [ ] The main app reads the payload and scans exactly the shared selection
- [ ] The scoped scan lands in the same review/summary/delete flow as the in-app path
- [ ] The extension performs no heavy analysis itself (stays within the memory ceiling)
- [ ] Uses the fallback documented in issue 10 if identifiers are not directly resolvable

## Blocked by

- 10 — Share Extension feasibility spike
- 02 — Scan a bucket → see duplicate groups (dHash engine)
