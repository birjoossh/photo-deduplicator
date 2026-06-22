# Architecture — Reclaim (Photo Deduplicator)

This document describes the **as-built** architecture after milestones M1–M3. It
complements `prd.md` (what & why), `tds.md` (detailed technical spec),
`DECISIONS.md` (ADRs), and `full-traceability-matrix.md` (REQ/TDS → code).

## 1. Overview

Reclaim is an **on-device** iOS app that helps users reclaim storage by finding
duplicate / near-duplicate photos, screenshots, and large videos, then guiding a
safe, explicit review-and-delete flow. A core design constraint is **privacy**:
all analysis runs locally — there are **zero network calls** in the analysis,
ranking, or review paths (REQ-006, REQ-011, REQ-070; TDS-003, TDS-004,
TDS-143–TDS-146).

The codebase is split into two layers with a deliberate boundary:

| Layer              | Target                         | Responsibility                                                                                 | Framework deps                       |
| ------------------ | ------------------------------ | ---------------------------------------------------------------------------------------------- | ------------------------------------ |
| **DedupEngine**    | Swift package (`DedupEngine/`) | Pure, platform-agnostic detection: perceptual hashing, clustering, quality scoring, thresholds | None (Foundation only)               |
| **Reclaim app**    | `App/` (iOS)                   | PhotoKit/Vision integration, view models, SwiftUI UI, persistence, monetization, observability | SwiftUI, PhotoKit, Vision, SwiftData |
| **ShareExtension** | `ShareExtension/`              | Lightweight share-sheet entry; resolves selection → App Group → opens app                      | UIKit, Photos                        |

Keeping detection logic in a framework-free package makes the most
behavior-critical code **fully unit-testable without PhotoKit or Vision**, and
keeps thresholds/ranking auditable.

## 2. Module map

### 2.1 DedupEngine (pure core)
`DedupEngine/Sources/DedupEngine/`
- `GrayscaleImage.swift` — platform-agnostic 8-bit grayscale buffer; the engine
  operates only on this type, carrying no UIKit/CoreGraphics dependency.
- `PerceptualHash.swift` — 64-bit dHash robust to mild edits, re-compression,
  and resolution changes.
- `QualityScore.swift` — pure best-shot quality scoring over `GrayscaleImage`.
- `Clustering.swift` — groups `AssetFingerprint`s into duplicate clusters.
- `Thresholds.swift` — single source of truth for tunable detection constants,
  backed by `config/thresholds-v1.json`.

### 2.2 App — Models (`App/Models/`)
Framework-light value types: `AssetSummary`, `AssetAnalysis`, `PhotoBucket`
(Day/Week/Month/Year), `ReviewGroup`, `GroupType`, `KeepRecommendation`,
`ExplanationTag`.

### 2.3 App — Services (`App/Services/`)
Protocol-fronted boundaries (each has a real impl + test seam):
- `PhotoLibraryService.swift` / `PhotoKitLibraryService.swift` —
  `PhotoLibraryServicing`: authorization state machine + bucket-scoped fetches.
- `AnalysisCache.swift` — `AnalysisCaching` over SwiftData for incremental
  re-scans; prunes rows for deleted assets.
- `ImageDecoder.swift` — produces downscaled grayscale renditions.
- `Store.swift` — freemium quota / entitlement model.
- `AppGroupBridge.swift` — App Group payload exchange with the share extension.
- `ObservabilityLogger.swift` — `ObservabilityLogging`; privacy-preserving event
  layer (default no-op logger; spy injected in tests).

### 2.4 App — Engine (`App/Engine/`)
- `AnalysisEngine.swift` — orchestrates the on-device pipeline, bridging
  PhotoKit/Vision into the pure `DedupEngine`. Defines injected collaborators
  (`ThumbnailLoading`, `FeaturePrinting`, `AnalysisCaching`) so it runs in tests
  with stubs. Two-stage matching: cheap dHash candidate generation → Vision
  feature-print precision.
- `VisionFeaturePrinter.swift` — `FeaturePrinting` via Vision.

### 2.5 App — ViewModels (`App/ViewModels/`)
`LibraryViewModel` (buckets, selection), `ScanViewModel` (scan phases,
progressive per-cluster results), `ReviewViewModel` (group review, keep-override,
delete summary).

### 2.6 App — Views (`App/Views/`)
SwiftUI: `RootView`, `ReclaimApp`, `PermissionView`, `BucketBrowserView`,
`ThumbnailGridView` (Photos-style grid, pinch-to-zoom density), `ScanFlowView` /
`ScanProgressView`, `GroupReviewView`, `DeleteSummaryView`, `PaywallView`,
`SettingsView`, `SharedScanFlowView`, plus `Support/` helpers.

### 2.7 Composition root
`App/AppModel.swift` — `@MainActor ObservableObject` owning long-lived services
and wiring view models. A production initializer builds real PhotoKit/Store/
Cache/Bridge services; a testing initializer injects all collaborators so the
share-extension flow is testable without real frameworks.

## 3. Key data flows

### 3.1 Scan & review
```
PhotoKit assets ─▶ AnalysisEngine
                     │  stage 1: dHash candidate generation (DedupEngine)
                     │  stage 2: Vision feature-print precision
                     ▼
                  Clustering (DedupEngine) ─▶ ReviewGroup + best-shot ranking
                     │  (progressive: emit per finalized cluster)
                     ▼
              ReviewViewModel ─▶ GroupReviewView ─▶ DeleteSummaryView
                                                       │ (paywall gate here only)
                                                       ▼
                                              explicit delete confirmation
```
- **Best-shot ranking** degrades to a neutral recommendation when the margin is
  below threshold (REQ-025, REQ-043; TDS-079–083).
- **Progressive results** emit per finalized cluster to avoid blank-screen waits,
  while the final set stays deterministic (REQ-125; TDS-198–200).

### 3.2 Share-extension handoff
```
Share sheet ─▶ ShareViewController (no heavy work; ~120 MB ceiling)
   │ resolves items → PhotoKit local identifiers
   │ writes selection to App Group
   ▼
opens reclaim://share ─▶ AppModel.handleURL → consumePendingSelection
   ▼
scoped ScanViewModel over ONLY the shared assets (scope isolation, TDS-190)
```
Scope isolation is critical: non-shared library assets must never leak into a
shared scan (REQ-045, REQ-056–058; verified by `ShareExtensionIntegrationTests`).

## 4. Cross-cutting concerns

- **Privacy / on-device only** — no network in analysis/ranking/review paths;
  enforced by release-readiness checks (TASK-M3-007).
- **Thresholds as config** — `config/thresholds-v1.json` is the single source of
  tunable constants; changes are treated as behavior changes requiring fixture
  review (TASK-X-002) and an ADR (TASK-X-004).
- **Observability** — privacy-preserving events/dimensions only (TDS-125–142);
  default no-op logger, no PII.
- **Monetization** — deterministic freemium quota in `Store`; the paywall is
  shown **only** at the pre-delete summary, never earlier (REQ-095–097).
- **Testability** — protocol seams at every framework boundary. Suite:
  **143 app tests + 57 DedupEngine tests**, all passing.

## 5. Testing & verification

- `App/` / `Tests/ReclaimTests/` — XCTest via
  `xcodebuild -scheme Reclaim -project Reclaim.xcodeproj test`.
- `DedupEngine/` — `swift test` (pure, fast, no simulator).
- Fixtures live in `fixtures/manifest.json`; expected outputs are reviewed when
  thresholds change.

## 6. Repository layout

```
App/              iOS app (Models, Services, Engine, ViewModels, Views)
ShareExtension/   Share-sheet entry point
DedupEngine/      Pure Swift package (detection core) + its tests
Tests/            Reclaim app XCTest suite
config/           thresholds-v1.json (tunable constants)
fixtures/         Test fixture manifest
Reclaim.xcodeproj App + ShareExtension + tests project
workflow/         Orchestrated milestone artifacts (selection/plan/feedback/done)
specs/, issues/   Working specs and issue notes
*.md              prd, tds, implementation-plan, traceability, decisions, etc.
```
