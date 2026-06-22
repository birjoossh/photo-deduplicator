# 05 — Incremental re-scan: SwiftData cache + ChangeObserver

**Type:** AFK

## What to build

Make repeat scans fast. Persist per-asset analysis results (perceptual hash,
feature print, quality score, junk flags, modification date) in a local SwiftData
store keyed by `PHAsset.localIdentifier`. On a re-scan, diff the current asset
set against the cache and only analyze new or changed assets, reusing cached
results otherwise. Observe library changes via `PHPhotoLibraryChangeObserver` to
keep the cache current.

The first scan of a bucket may be slow; every scan afterward should be
near-instant.

## Acceptance criteria

- [ ] Analysis results are persisted in SwiftData keyed by `localIdentifier`
- [ ] Re-scanning a previously scanned bucket only analyzes new/changed assets (verified by timing or instrumentation)
- [ ] `PHPhotoLibraryChangeObserver` updates the cache when assets are added/removed
- [ ] Cached entries are invalidated when an asset's `modificationDate` changes
- [ ] A second scan of an unchanged bucket completes near-instantly

## Blocked by

- 02 — Scan a bucket → see duplicate groups (dHash engine)
