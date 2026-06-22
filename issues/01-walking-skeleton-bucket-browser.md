# 01 — Walking skeleton: photo access + Year/Month bucket browser

**Type:** AFK

## What to build

Stand up the buildable project skeleton and the first end-to-end path: the app
requests full photo-library access and displays the user's library grouped into
Year and Month buckets, each showing a photo count.

This is the walking skeleton — it must compile, run, and be demoable. It includes
the XcodeGen project (`project.yml`) generating the iOS app target (iOS 17),
the PhotoKit authorization flow, a bucketing fetch, and a SwiftUI list. No
detection or deletion yet.

Permission states must be handled: full access (proceed), denied (explain + link
to Settings), and limited (prompt to grant full access, since limited breaks the
use case).

## Acceptance criteria

- [ ] `xcodegen generate` produces a project that builds for an iOS Simulator destination
- [ ] On first launch the app requests full photo-library read/write access
- [ ] Denied and limited-access states show an explanatory screen with a path to Settings / grant full access
- [ ] With access granted, the library is fetched and grouped into Year and Month buckets
- [ ] Each bucket row shows its photo count
- [ ] Architecture follows MVVM with a dependency-injected `PhotoLibraryService`

## Blocked by

None - can start immediately.
