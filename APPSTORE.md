# App Store Launch Metadata & Checklist (Issue 12)

**App:** Reclaim — Photo Cleaner · **Bundle:** `com.brijgupta.reclaim`

## Privacy nutrition label
**Data collected: None.** Verified in code — there is no networking layer of any
kind (no `URLSession`/sockets), PhotoKit image loading sets
`isNetworkAccessAllowed = false`, and all analysis (dHash, Vision feature prints,
quality scoring, SwiftData cache) runs and stays on-device. A
`PrivacyInfo.xcprivacy` manifest is bundled declaring:
- `NSPrivacyTracking = false`, no tracking domains
- `NSPrivacyCollectedDataTypes = []` (nothing collected)
- Required-reason API: `UserDefaults` (CA92.1)

App Store Connect → App Privacy answers: **"Data Not Collected"** for every
category.

## Listing copy
- **Name:** Reclaim
- **Subtitle:** Find duplicates & free up space
- **Promotional text:** Clean up your camera roll in minutes — duplicates,
  near-duplicates, screenshots, and big videos. 100% private, on-device.
- **Keywords:** duplicate photos,cleaner,storage,free space,screenshots,
  near duplicate,burst,camera roll,gemini,clean
- **Description:**
  > Reclaim finds the photos quietly eating your storage and helps you delete
  > them safely — without sending a single photo off your iPhone.
  >
  > • Goes beyond Apple's built-in duplicate finder: catches near-duplicates,
  >   burst shots, and slight retakes — not just exact copies.
  > • Junk cleanup: screenshots and oversized videos.
  > • Smart "best shot" — Reclaim suggests the sharpest photo to keep and
  >   pre-selects the rest, but you're always in control.
  > • Review by Year/Month, see exactly how much space you'll free.
  > • 100% on-device. Nothing is ever uploaded. Deletions go to Recently Deleted
  >   for 30 days, so nothing is lost by accident.
  >
  > Free to scan and see everything. Reclaim Pro unlocks unlimited cleanup.

## Pricing (from `DECISIONS.md`)
- Reclaim Pro Monthly — $1.99 · Annual — $11.99 (3-day free trial) · Lifetime — $14.99
- Free tier: scan/view unlimited + 10 free deletes, then paywall.

## Screenshot plan (6.7" + 6.1")
1. Bucket browser — "See where your storage is going" (Year/Month list).
2. Review grid — "Near-duplicates Apple misses" (group with Keep badge).
3. Running total — "Know exactly what you'll free" (selection bar).
4. Delete summary — "Safe by design — 30-day Recently Deleted."
5. Privacy — "100% on-device. Nothing uploaded."

## Performance notes (measured / by design)
- **Memory:** the engine never holds full-resolution images — each asset is
  decoded to a ≤256 px grayscale buffer (`AnalysisConfig.thumbnailMaxDimension`),
  hashed/scored, then released. Vision feature prints run **only within Stage-1
  clusters**, bounding ML cost to candidates. Scan runs off the main thread; UI
  stays responsive with cancellable progress.
- **Incremental re-scan:** verified by `AnalysisEngineTests` — a second scan of an
  unchanged scope performs **zero** thumbnail loads and reuses 100% of cached
  rows (SwiftData, keyed by `localIdentifier`, invalidated on `modificationDate`).
- **Large-library validation (manual, on device):** run a full scan on a
  10k–50k-asset library; confirm no OOM and smooth scrolling. Simulators lack a
  real library, so this is a pre-submission device step.

## Pre-submission checklist
- [ ] Create the 3 IAP products in App Store Connect (IDs/prices in `DECISIONS.md`).
- [ ] Set a real `DEVELOPMENT_TEAM` in `project.yml`, register App Group + bundle IDs.
- [ ] Add a real app icon (placeholder `AppIcon` set is committed).
- [ ] Device test: full scan, delete → Recently Deleted, share-sheet handoff.
- [ ] StoreKit sandbox: purchase + restore + gating.
- [ ] Fill App Privacy = "Data Not Collected"; upload screenshots above.
