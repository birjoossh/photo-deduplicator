# 02 — Scan a bucket → see duplicate groups (dHash engine)

**Type:** AFK

## What to build

The core differentiating path: select a Year/Month bucket, scan it, and see
visually-similar photos grouped together in a review grid. No deletion yet.

Build the standalone `DedupEngine` Swift package (pure logic, no PhotoKit/UIKit)
containing: a perceptual hash (dHash, 64-bit) with Hamming distance, and a
time-windowed union-find clusterer that groups assets when they are within a
Hamming threshold AND a time window, or share a burst identifier. The package
ships with unit tests runnable via `swift test` (no simulator).

In the app, bridge each in-scope `PHAsset` to the engine's `GrayscaleImage`
(via a downscaled rendition from `PHCachingImageManager`, no forced iCloud
download), run the engine over the selected bucket, and render the resulting
groups (≥2 photos) in a SwiftUI review grid.

## Acceptance criteria

- [ ] `DedupEngine` package builds and `swift test` passes for hashing + clustering
- [ ] dHash produces Hamming distance 0 for identical images and grows with dissimilarity
- [ ] Clustering groups near-identical assets and separates clearly distinct ones
- [ ] Selecting a bucket runs the scan with a visible progress indicator (cancellable)
- [ ] Detected groups (≥2 assets) render in a review grid; non-duplicates are not shown
- [ ] Image loading uses medium-res renditions with network access off by default

## Blocked by

- 01 — Walking skeleton: photo access + Year/Month bucket browser
