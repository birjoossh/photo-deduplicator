# Product Requirements Document — Photo Dedup (working title)

**Status:** Draft for review · **Date:** 2026-06-21 · **Platform:** iOS (iPhone) · **Owner:** Brij

---

## 1. Problem & Opportunity

**REQ-001** iPhone users accumulate thousands of redundant assets — burst shots, near-identical retakes, re-saved images from chats, screenshots, and oversized videos — that consume device + iCloud storage and make the camera roll harder to navigate.

**REQ-002** Apple Photos' built-in duplicate feature is useful but insufficient because it primarily catches near-exact duplicates and does not solve the broader cleanup problem of near-duplicates, junk classes, and review ergonomics.

**REQ-003** The product opportunity is to provide a safer, faster, more valuable cleanup workflow that goes beyond Apple while preserving explicit user control.

## 2. Product Principles

- **REQ-004 — Trust before throughput.** The app must never optimize speed at the expense of user confidence.
- **REQ-005 — Review is the product.** Detection quality matters, but review confidence is the core user-facing value.
- **REQ-006 — On-device by default.** Privacy is part of the product promise.
- **REQ-007 — Beat Apple on scope, not hidden automation.** The product must find more useful cleanup candidates while keeping the user in control.
- **REQ-008 — Fast path for easy wins.** Screenshots, large videos, and obvious duplicate groups should feel low-friction.

## 3. Goals & Non-Goals

### Goals
- **REQ-009** Help users reclaim storage by removing duplicates, near-duplicates, and junk.
- **REQ-010** Clearly out-deliver Apple's native dedup on breadth and usability.
- **REQ-011** Keep all analysis **100% on-device**.
- **REQ-012** Ship a focused, polished v1 to the App Store with freemium monetization.
- **REQ-013** Earn a perception of being **safe**, **fast**, and **worth paying for**.

### Non-Goals (v1)
- **REQ-014** No cloud processing or cross-device dedup.
- **REQ-015** No editing photos, organizing albums, or general gallery management.
- **REQ-016** No background auto-cleanup without explicit review.
- **REQ-017** No Android or iPad-first experience work in v1.
- **REQ-018** No expectation that the app can appear inside **Photos → Utilities**.
- **REQ-019** No attempt to replace Apple Photos as the primary browser.

## 4. Target Users & Jobs To Be Done

### Primary user
**REQ-020** The primary user is an everyday iPhone owner with a large, messy camera roll who wants to free space without risking important photos.

### Secondary user segments
- **REQ-021** Panic cleaner: opens the app due to low-storage pressure and wants immediate space recovery.
- **REQ-022** Periodic organizer: uses the app on a recurring maintenance cadence.
- **REQ-023** Privacy-sensitive user: wants useful local analysis without cloud processing.

### Jobs to be done
- **REQ-024** Show removable items quickly.
- **REQ-025** Help choose the best photo from a burst or cluster.
- **REQ-026** Make reclaimable space obvious before commit.
- **REQ-027** Preserve user control when suggestions are wrong.

## 5. Success Metrics

### Product success metrics
- **REQ-028** Track median time from first open to first completed delete session.
- **REQ-029** Track median reclaimable space surfaced per active user session.
- **REQ-030** Track review-to-delete conversion rate.
- **REQ-031** Track free-to-paid conversion at the pre-delete summary paywall.
- **REQ-032** Track 7-day and 30-day retained usage for users with large libraries.

### Quality and trust metrics
- **REQ-033** Track crash-free session rate.
- **REQ-034** Track median scan time per 1,000 assets.
- **REQ-035** Track false-positive complaint rate.
- **REQ-036** Track delete-cancel rate after grouped suggestions are shown.
- **REQ-037** Track share-extension completion rate.

### Guardrail metrics
- **REQ-038** Track percentage of groups manually overridden by users.
- **REQ-039** Track percentage of deletion attempts failing due to permission or platform limits.
- **REQ-040** Track review abandonment on large groups.

## 6. Value Proposition & Differentiation

1. **REQ-041** Go beyond exact-copy detection by finding near-duplicates and junk categories Apple does not prioritize.
2. **REQ-042** Keep all photo analysis local to the device.
3. **REQ-043** Provide best-shot suggestions with full manual override.
4. **REQ-044** Always show estimated reclaimed space before deletion.
5. **REQ-045** Support a Photos share-sheet entry point for scoped cleanup.
6. **REQ-120** Offer a familiar Apple Photos–style thumbnail browser with Day / Week / Month / Year filters and pinch-to-zoom density.
7. **REQ-125** Surface duplicate and junk groups progressively during analysis so review can begin immediately instead of waiting on a full-scan blank screen.

## 7. User Flows

### 7.1 In-app cleanup (primary)
1. **REQ-046** User grants full photo-library access.
2. **REQ-047** App shows Year / Month buckets with asset count, scan status, and estimated reclaimable space.
3. **REQ-048** User opens a bucket and the app analyzes only that bucket scope.
4. **REQ-049** App presents duplicate, near-duplicate, and junk groups.
5. **REQ-050** App suggests one or more keep candidates and pre-selects likely removals where confidence is sufficient.
6. **REQ-051** User can review, toggle, deselect, or keep all.
7. **REQ-052** App shows final summary: selected count, bytes to free, and paywall state if relevant.
8. **REQ-053** User explicitly confirms deletion.
9. **REQ-054** iOS presents its own confirmation dialog.
10. **REQ-055** On success, assets move to **Recently Deleted** and the app shows completion feedback.

### 7.2 Share-sheet entry (secondary)
1. **REQ-056** User multi-selects assets in Apple Photos and opens the app from the share sheet.
2. **REQ-057** The app analyzes only the provided selection.
3. **REQ-058** The app reuses the same review, summary, and delete flow semantics as the main app.

### 7.3 Permission recovery
1. **REQ-059** The app must handle denied and limited photo access states.
2. **REQ-060** The app must explain the consequence of limited access in plain language.
3. **REQ-061** The app must offer retry / manage access / continue-with-limits behaviors where supported.

### 7.4 Home browser, selection, and progressive review
1. **REQ-120** The home screen presents an Apple Photos–style thumbnail grid of the in-scope library, not only a textual bucket list.
2. **REQ-121** The user can filter / group the grid by **Day, Week, Month, and Year** time buckets.
3. **REQ-122** The user can select an entire bucket's assets at once, or select individual assets within a bucket, before or during analysis.
4. **REQ-123** The user can pinch in / out to show fewer / more thumbnails per row, mirroring Apple Photos density behavior.
5. **REQ-124** At the accept stage of a duplicate group, the user can override which photo is kept (change the suggested best-shot) before deletion is committed.
6. **REQ-125** When analyzing a large scope, the app returns results incrementally as each cluster / sub-batch finishes, rather than waiting for the whole batch, so the user is never left staring at a blank screen.

## 8. Scope by Version

### v1 (MVP)
- **REQ-062** Full-library permission flow including denied and limited states.
- **REQ-063** Time-bucket browser (Year / Month).
- **REQ-064** Duplicate and near-duplicate detection.
- **REQ-065** Best-shot suggestion plus fully overridable review grid.
- **REQ-066** Junk classes: screenshots and large videos.
- **REQ-067** Batch delete with summary and Recently Deleted safety messaging.
- **REQ-068** Share Extension entry point.
- **REQ-069** Freemium monetization.
- **REQ-070** On-device privacy posture and accurate App Store privacy labeling.

### v1.1 (fast-follow)
- **REQ-071** Junk classes: blurry photos and text / receipt / document-like shots.
- **REQ-072** Optional high-accuracy full-resolution analysis mode.
- **REQ-073** Alternate manual review mode such as swipe triage.

### Deferred / future
- **REQ-074** Cross-device dedup.
- **REQ-075** Smart cleanup reminders or notifications.
- **REQ-076** More sophisticated video dedup.
- **REQ-077** Album-aware cleanup suggestions.

## 9. Feature Requirements & Acceptance Criteria

| Requirement ID | Feature | Acceptance criteria |
|---|---|---|
| **REQ-078** | Time-bucket browser | App shows Year / Month buckets with asset count; empty buckets are not shown; bucket open time stays within the release performance target. |
| **REQ-079** | Duplicate / near-duplicate grouping | Every suggested deletion appears inside a visible group; no asset is auto-deleted; groups can be skipped without side effects. |
| **REQ-080** | Best-shot suggestion | Each group has at least one explicit keep recommendation or an intentional neutral state; user can override any suggestion before deletion. |
| **REQ-081** | Junk detection | Screenshots and large videos are reviewable as dedicated classes in v1 and follow the same explicit review + delete confirmation flow. |
| **REQ-082** | Delete summary | Summary always shows selected asset count and estimated bytes to reclaim; paywall, if shown, appears before deletion is attempted. |
| **REQ-083** | Share Extension | Extension launches into a scoped analysis flow; unrelated library assets are not shown in that session. |
| **REQ-084** | Freemium gating | Free users can scan and review all candidates; deletion is limited only by the configured free quota; quota behavior is deterministic and testable. |
| **REQ-120** | Photos-style thumbnail browser | Home screen renders a lazy thumbnail grid over the in-scope library; scrolling stays smooth and memory-bounded on large libraries. |
| **REQ-121** | Day / Week / Month / Year filters | User can switch grid grouping across Day, Week, Month, Year; aggregation is deterministic and empty buckets are not shown. |
| **REQ-122** | Bucket and item selection | User can select all assets in a bucket or individual assets; selected count is always visible; selection survives granularity/zoom changes. |
| **REQ-123** | Pinch-to-zoom density | Pinch in/out changes thumbnails-per-row across defined zoom levels; density is presentation-only and never changes selection or analysis results. |
| **REQ-124** | Keep-override at accept | Within any duplicate group, the user can change which asset is kept at the accept/summary stage; the deletion set updates accordingly and at least one keep is always retained. |
| **REQ-125** | Progressive scan results | Groups appear incrementally as clusters finalize during a scan; the user can begin reviewing before the full scope completes; the final result set is deterministic. |

## 10. Trust & Safety Requirements

- **REQ-085** The app must never delete without explicit user initiation plus the iOS system confirmation dialog.
- **REQ-086** The app must never present probabilistic suggestions as guaranteed truth.
- **REQ-087** The app must always allow users to unselect any candidate before deletion.
- **REQ-088** The app must always communicate that deleted items move to **Recently Deleted**.
- **REQ-089** The app should explain, at least lightly, why a photo is suggested for removal or kept.
- **REQ-090** Copy such as "safe to delete" must only be used where confidence and product review justify it.

## 11. Monetization

**Freemium — "free to find, pay to remove."**

- **REQ-091** Free users can scan and review all detected duplicates / junk and see reclaimable-space totals.
- **REQ-092** Paid unlock is required for bulk deletion beyond a small free quota.
- **REQ-093** Free-tier delete policy is 10 lifetime deletes before hard paywall gating.
- **REQ-094** Supported price points are monthly $1.99, annual $11.99 with a 3-day free trial, and lifetime $14.99.
- **REQ-095** Paywall presentation happens at the pre-delete summary after value demonstration.

### Monetization guardrails
- **REQ-096** The free tier must be useful enough to validate product value.
- **REQ-097** The paywall must not interrupt scanning or basic review.
- **REQ-098** Lifetime pricing exists because this is an occasional-use category.

## 12. Constraints & Hard Platform Limits

- **REQ-099** iOS always shows its own deletion confirmation dialog.
- **REQ-100** Deleted assets go to **Recently Deleted**; the app does not own permanent-delete semantics.
- **REQ-101** The app cannot insert itself into unsupported Apple Photos UI surfaces.
- **REQ-102** Background execution time and extension budgets may constrain large scans.
- **REQ-103** Limited Photos permission reduces coverage and may reduce confidence.

## 13. Risks & Open Questions

### Product risks
- **REQ-104** False positives can destroy trust even when the raw model quality is good.
- **REQ-105** Paywall timing can reduce conversion if users feel blocked too early.
- **REQ-106** Large libraries can create scan times that make the app feel slow.

### Open questions
- **REQ-107** Decide whether best-shot suggestions should include explanation labels such as `sharper` or `higher resolution`.
- **REQ-108** Decide whether large groups should default to collapsed or expanded review.
- **REQ-109** Decide whether to support an explicit "keep all" affordance at group and bucket level.
- **REQ-110** Define the minimum device performance target for acceptable scan latency.

## 14. Out of Scope Clarifications

The following are explicitly out of scope for v1 unless re-approved:
- **REQ-111** Fully automatic cleanup without review.
- **REQ-112** Background scanning of the entire library for proactive alerts.
- **REQ-113** Social, cloud, or server-backed photo processing.
- **REQ-114** Non-iPhone-first UI optimization work.
- **REQ-115** General-purpose gallery browsing or album management.

## 15. Release Readiness

v1 is ready for implementation when:
- **REQ-116** Acceptance criteria are mirrored in technical specs and tests.
- **REQ-117** Thresholds and quality bars are defined well enough that engineers or agents do not invent product behavior.
- **REQ-118** Permission, failure, and paywall states are explicitly designed.
- **REQ-119** Trust language is reviewed alongside the actual UX.

## 16. User feedback
- **REQ-126** Continue to identify screenshots and large videos by default (preserving REQ-066 and REQ-081), but make this behavior user-configurable so the user can choose whether to include them.
- **REQ-127** When the user open the app, loading of photos is very slow. Show the pics as it is loaded rather than waiting for whole batch to finish. 
- **REQ-128** When presenting the results to the users, accept the best copy
- **REQ-129** Make the time buckets foldable, so the user can fold a bucket. Eg. if the user clicks on the year 2026, it should toggle to expand/fold
- **REQ-130** Use  cacheing of the photos meta data per bucket, to avoid scanning everytime the app is opened. Use fast lookup to identify any new photo and update the cache. 
- **REQ-131** App is unresponsive while the photos are loading. Use async loading method to make the application responsive. 
