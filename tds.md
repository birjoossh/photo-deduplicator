# Technical Design Specification — Photo Dedup

**Status:** Draft for review · **Date:** 2026-06-21 · **Platform:** iOS (iPhone)

---

## 1. Purpose

**TDS-001** This document translates the PRD into an implementation-ready technical contract for an iPhone-first, on-device photo cleanup app.

**TDS-002** Its purpose is to reduce ambiguity so engineers and coding agents can implement milestones without inventing hidden behavior, thresholds, or failure handling.

## 2. System Invariants

The following rules are non-negotiable unless the PRD changes:

- **TDS-003** All asset analysis must occur on-device.
- **TDS-004** No photo or video bytes may be uploaded to external services.
- **TDS-005** Deletion must always require explicit user action plus the native iOS confirmation dialog.
- **TDS-006** Every suggested deletion must belong to an explicit, reviewable group or junk list.
- **TDS-007** Every asset shown in review must have a stable local identifier.
- **TDS-008** Share-extension sessions must be scoped only to the assets provided by the extension.
- **TDS-009** Grouping and ranking are separate decisions and must stay separate in code and tests.
- **TDS-010** If confidence is insufficient, the system must degrade to a neutral review state.

## 3. Architecture Overview

### Major modules
- **TDS-011** Asset access layer: fetches `PHAsset` metadata and handles Photos authorization states.
- **TDS-012** Feature extraction layer: derives lightweight signals used for grouping and ranking.
- **TDS-013** Candidate generation layer: narrows the search space before expensive similarity work.
- **TDS-014** Similarity engine: scores likely duplicate / near-duplicate pairs.
- **TDS-015** Grouping engine: forms reviewable groups from pairwise similarity relationships.
- **TDS-016** Best-shot ranking engine: chooses keep candidates within a group.
- **TDS-017** Junk classifier: surfaces screenshots and large videos in v1.
- **TDS-018** Review projection layer: converts internal results into UI-facing sections and summaries.
- **TDS-019** Deletion orchestrator: submits selected asset identifiers to Photos deletion APIs.
- **TDS-020** Entitlement / paywall layer: enforces free quota and paid unlocks.
- **TDS-021** Local analytics / observability layer: records product and quality events without violating privacy posture.

## 4. Data Model

### Core entities

#### Asset
- **TDS-022** Stable local identifier.
- **TDS-023** Media type.
- **TDS-024** Creation date.
- **TDS-025** Pixel width / height.
- **TDS-026** Duration for video.
- **TDS-027** File size estimate if available.
- **TDS-028** Screenshot flag where derivable.
- **TDS-029** Optional derived signals such as blur score, perceptual hash, embedding vector, and quality score.

#### CandidatePair
- **TDS-030** `assetAId`
- **TDS-031** `assetBId`
- **TDS-032** Coarse match reason.
- **TDS-033** Similarity scores by method.
- **TDS-034** Final pair confidence.

#### SimilarityGroup
- **TDS-035** Stable group ID.
- **TDS-036** Ordered member asset IDs.
- **TDS-037** Group type.
- **TDS-038** Group confidence.
- **TDS-039** Optional explanation metadata.

#### KeepRecommendation
- **TDS-040** Group ID.
- **TDS-041** Recommended keep asset IDs.
- **TDS-042** Ranking scores by signal.
- **TDS-043** Confidence bucket: high, medium, low, neutral.
- **TDS-044** Optional explanation tags for UI.

#### DeletionPlan
- **TDS-045** Selected asset IDs.
- **TDS-046** Estimated bytes to reclaim.
- **TDS-047** Source sections and group IDs.
- **TDS-048** Free-tier quota impact.
- **TDS-049** Eligibility state.

#### MonetizationState
- **TDS-050** Lifetime free delete count consumed.
- **TDS-051** Entitlement state.
- **TDS-052** Trial state where applicable.
- **TDS-053** Last paywall presentation context.

## 5. Processing Pipeline Contracts

### Stage 1: Asset ingestion
- **TDS-054** Input: Photos authorization context and optional share-extension asset set.
- **TDS-055** Output: normalized asset records for the current scope.
- **TDS-056** Must support full access, limited access, and denied states.
- **TDS-057** Must never widen share-extension scope to the full library.
- **TDS-058** Must exclude assets that cannot be resolved into stable local identifiers.

### Stage 2: Metadata normalization
- **TDS-059** Input: raw Photos metadata.
- **TDS-060** Output: normalized `Asset` records.
- **TDS-061** Must normalize dates, media type, dimensions, and available size signals.
- **TDS-062** Must preserve enough metadata for grouping, ranking, reclaim estimate, and UI display.
- **TDS-063** Missing fields must degrade gracefully rather than fail the pipeline.

### Stage 3: Candidate generation
- **TDS-064** Input: normalized assets.
- **TDS-065** Output: bounded set of `CandidatePair` rows.
- **TDS-066** Must use cheap heuristics first, such as temporal locality, burst relationships, and lightweight visual fingerprints.
- **TDS-067** Must avoid all-pairs comparison for large buckets.
- **TDS-068** Candidate generation must be deterministic for the same input set and threshold config.

### Stage 4: Similarity scoring
- **TDS-069** Input: candidate pairs.
- **TDS-070** Output: scored pairs with pair confidence.
- **TDS-071** Must separate exact-duplicate and near-duplicate scoring paths where useful.
- **TDS-072** Must record per-method scores for debugging and tuning.
- **TDS-073** Thresholds must be versioned and testable.

### Stage 5: Group formation
- **TDS-074** Input: scored pairs.
- **TDS-075** Output: `SimilarityGroup` set.
- **TDS-076** Every output group must be reviewable in UI.
- **TDS-077** Group membership must be stable for a fixed config.
- **TDS-078** Weakly connected clusters should be split rather than forming ambiguous mega-groups.

### Stage 6: Best-shot ranking
- **TDS-079** Input: group members and quality signals.
- **TDS-080** Output: `KeepRecommendation`.
- **TDS-081** Ranking must remain independent from group membership.
- **TDS-082** Ranking should consider available quality signals where defensible.
- **TDS-083** If no clear winner exists, emit a neutral recommendation.

### Stage 7: Junk classification
- **TDS-084** Input: normalized assets.
- **TDS-085** Output: junk review collections.
- **TDS-086** v1 must support screenshots and large videos.
- **TDS-087** Future junk types must fit the same review + deletion contract.
- **TDS-088** Junk outputs are suggestions, not actions.

### Stage 8: Review projection
- **TDS-089** Input: groups, recommendations, junk collections, and monetization state.
- **TDS-090** Output: view models for sections, groups, summaries, and counts.
- **TDS-091** UI models must support override, explanation, and selection state.
- **TDS-092** Review projection must distinguish suggestion from final user selection.
- **TDS-093** Summary must compute selected count and estimated bytes to reclaim.

### Stage 9: Deletion execution
- **TDS-094** Input: `DeletionPlan`.
- **TDS-095** Output: deletion result state.
- **TDS-096** Must pass only currently selected assets.
- **TDS-097** Must respect free quota and paywall gating before Photos deletion APIs are called.
- **TDS-098** Must handle user cancellation, API failure, and partial edge cases cleanly.
- **TDS-099** On success, refresh affected UI state without implying permanent deletion.

## 6. Threshold Governance

- **TDS-100** All similarity and ranking thresholds must live in a dedicated configuration surface.
- **TDS-101** Threshold config must be versioned.
- **TDS-102** Threshold changes are behavior changes and require regression coverage.
- **TDS-103** Magic numbers in feature code are prohibited.
- **TDS-104** UI confidence buckets must map to explicit threshold ranges.

## 7. Performance Envelope

### Targets
- **TDS-105** Bucket browsing should feel immediate on a modern iPhone.
- **TDS-106** Scan time per 1,000 assets must stay within the release performance target.
- **TDS-107** Memory usage must remain safe for both the host app and share extension.
- **TDS-108** Large scans should support progressive results where practical (now a firm contract — see **TDS-198**–**TDS-200**).

### Strategies
- **TDS-109** Prefer metadata and downsampled representations before high-cost image work.
- **TDS-110** Cache derived signals where allowed and safe.
- **TDS-111** Use incremental scheduling to avoid blocking the main thread.
- **TDS-112** Tune separately for app and share-extension constraints.

## 8. UX-State Contracts

- **TDS-113** Authorization denied.
- **TDS-114** Authorization limited.
- **TDS-115** Empty bucket / no candidates found.
- **TDS-116** Scan in progress.
- **TDS-117** Scan partial / interrupted.
- **TDS-118** Review ready.
- **TDS-119** Deletion summary ready.
- **TDS-120** Paywall required.
- **TDS-121** Deletion canceled by user.
- **TDS-122** Deletion failed.
- **TDS-123** Deletion completed.

**TDS-124** Each state must have a clear trigger, exit condition, and minimum UI payload.

## 9. Observability

### Required events
- **TDS-125** Scan started.
- **TDS-126** Scan completed.
- **TDS-127** Scan failed.
- **TDS-128** Group count produced.
- **TDS-129** Junk count produced.
- **TDS-130** Review override performed.
- **TDS-131** Delete summary shown.
- **TDS-132** Paywall shown.
- **TDS-133** Purchase completed.
- **TDS-134** Delete confirmed.
- **TDS-135** Delete canceled.
- **TDS-136** Delete failed.

### Required dimensions
- **TDS-137** Entry source.
- **TDS-138** Asset scope size.
- **TDS-139** Bucket type.
- **TDS-140** Scan duration bucket.
- **TDS-141** Entitlement state.
- **TDS-142** App version and threshold config version.

## 10. Security & Privacy

- **TDS-143** No remote transmission of asset bytes.
- **TDS-144** No logging of sensitive filenames or thumbnails.
- **TDS-145** Analytics must avoid reconstructable personal content.
- **TDS-146** Privacy disclosures must remain aligned with runtime behavior.

## 11. Test Strategy

### Unit tests
- **TDS-147** Threshold mapping.
- **TDS-148** Candidate generation determinism.
- **TDS-149** Group splitting / merging rules.
- **TDS-150** Ranking neutrality when confidence is weak.
- **TDS-151** Free quota and entitlement transitions.

### Integration tests
- **TDS-152** Full-library scan flow.
- **TDS-153** Share-extension scoped analysis flow.
- **TDS-154** Permission downgrade / recovery flow.
- **TDS-155** Delete summary and paywall gating flow.
- **TDS-156** Photos deletion API happy path and cancellation path.

### Edge-case matrix
- **TDS-157** Burst shots with tiny exposure changes.
- **TDS-158** Edited copies versus originals.
- **TDS-159** Screenshots with markup changes.
- **TDS-160** Similar photos across month boundaries.
- **TDS-161** Very large groups.
- **TDS-162** Assets missing size metadata.
- **TDS-163** Low-memory conditions.
- **TDS-164** Extension runtime pressure.

## 12. Traceability to PRD

- **TDS-165** Every implementation milestone must map back to PRD requirements and acceptance criteria.
- **TDS-166** PRD scope items map to owning module(s).
- **TDS-167** Each acceptance criterion maps to one or more tests.
- **TDS-168** Each threshold-backed behavior maps to config plus regression coverage.
- **TDS-169** Each user-visible failure state maps to a technical trigger and fallback behavior.
- **TDS-170** A lightweight traceability table must be maintained in docs.

## 13. Milestone-Oriented Delivery

### Milestone 1
- **TDS-171** Authorization + asset ingestion.
- **TDS-172** Year / Month bucket browser.
- **TDS-173** Screenshot and large-video junk detection.
- **TDS-174** Review UI skeleton with manual selection.

### Milestone 2
- **TDS-175** Candidate generation + similarity scoring.
- **TDS-176** Group formation.
- **TDS-177** Best-shot recommendation.
- **TDS-178** Delete summary.

### Milestone 3
- **TDS-179** Deletion orchestration.
- **TDS-180** Freemium quota and paywall.
- **TDS-181** Share extension.
- **TDS-182** Observability and performance tuning.

## 14. Explicit Non-Requirements

- **TDS-183** No server-backed inference or cloud-assisted duplicate detection.
- **TDS-184** No automatic deletion without review.
- **TDS-185** No required background full-library scanning in v1.
- **TDS-186** No full photo-management feature set beyond cleanup.

## 15. Ready-for-Implementation Checklist

- **TDS-187** All invariants are reflected in code structure and tests.
- **TDS-188** Threshold config exists as a named, versioned artifact.
- **TDS-189** Failure states have explicit UI and technical handling.
- **TDS-190** Share-extension scoping is tested separately from full-library scanning.
- **TDS-191** Ranking, grouping, deletion, and monetization are modeled as separate responsibilities.

## 16. Home Browser, Selection, and Progressive Review

Added to satisfy `REQ-120`–`REQ-125`.

### Thumbnail browser & time filters
- **TDS-192** The home screen must render an Apple Photos–style lazy thumbnail grid over the in-scope library, not only a textual bucket list. (`REQ-120`)
- **TDS-193** Time bucketing must support **Day, Week, Month, and Year** granularities with deterministic aggregation and stable newest-first ordering; empty buckets are excluded. Extends `TDS-172`. (`REQ-121`)
- **TDS-194** Thumbnail loading for the grid must be lazy, memory-bounded, and cancellable so large grids stay within the performance/memory envelope. Ties `TDS-107`, `TDS-109`, `TDS-111`. (`REQ-120`)

### Selection
- **TDS-195** The selection model must support selecting an entire bucket and selecting individual assets, exposing a stable, always-visible selected-count. Selection must persist across granularity and zoom changes and stay separate from analysis state. Ties `TDS-091`, `TDS-092`. (`REQ-122`)
- **TDS-196** Grid density must be user-adjustable via pinch across defined zoom levels sourced from the versioned config surface (`config/thresholds-v1.json` → `presentation`). Density is presentation-only and must not alter selection or analysis semantics. Ties `TDS-100`, `TDS-103`. (`REQ-123`)

### Accept-stage keep override
- **TDS-197** At the accept/summary stage the user must be able to change which asset is kept within a duplicate group; the `DeletionPlan` must re-derive accordingly while preserving the keep-at-least-one invariant. Grouping must remain unchanged when only the keep choice changes (ranking ≠ grouping). Extends `TDS-091`, `TDS-092`; ties `TDS-081`, `TDS-083`. (`REQ-124`)

### Progressive results
- **TDS-198** The processing pipeline must emit reviewable groups incrementally as each cluster / ingest sub-batch is finalized; the UI must not block on full-scope completion. Sub-batch size and emit cadence come from the versioned config surface (`streaming`). Supersedes `TDS-108`. (`REQ-125`)
- **TDS-199** Progressive emission must never display a group before that cluster's membership is finalized, and the final result set must remain deterministic for a fixed input set and threshold version. Ties `TDS-068`, `TDS-077`. (`REQ-125`)
- **TDS-200** The UI must present incremental results with an explicit in-progress affordance and a stable transition to the completed state. Ties `TDS-116`, `TDS-117`, `TDS-124`. (`REQ-125`)

## 17. Verified Implementation Gaps (M4 Remediation)

Added after the M1–M3 sign-off when verification against the running app found
requirements that were marked complete but are not actually delivered. Each item
below tightens an existing contract so the gap is closed and re-verifiable. These
are the scope of **Milestone 4**.

### Progressive results emit too late (`REQ-024`, `REQ-125`)
- **TDS-201** The ingest stage (per-asset thumbnail + dHash + quality) must be processed in sub-batches of `streaming.ingest_sub_batch_size`. After each sub-batch, clustering must run over the assets ingested so far and emit any newly-finalizable clusters, so the first reviewable groups appear well before full-scope ingest completes. Strengthens `TDS-198`: emission must **not** be deferred until the entire ingest pass is done (the current behavior, which leaves the user on a blank progress screen for nearly the whole scan and fails `REQ-024`). (`REQ-024`, `REQ-125`)
- **TDS-202** Incremental emission during ingest must remain deterministic and must never emit a non-finalized cluster (`TDS-199`). With assets processed in creation-date order, a cluster is finalizable only once an asset more than `timeWindow` newer than the cluster's latest member is observed **and** no still-open burst id could extend it (the clusterer links by `hamming AND timeWindow`, **or** `sameBurst` — `Clustering.swift`). Burst-spanning clusters must not be emitted until burst membership is provably closed. Ties `TDS-068`, `TDS-077`, `TDS-199`. (`REQ-024`, `REQ-125`)
- **TDS-203** `REQ-024` acceptance must be measured by **time-to-first-group relative to total scan**, not merely "emitted before finished." A perf/integration assertion must confirm the first group emits within a bounded fraction of total ingest on a representative multi-sub-batch scope. Supersedes the weak `ProgressiveScanTests` assertions that pass on 4-asset fixtures. Ties `TDS-106`, `TDS-140`. (`REQ-024`)

### Bucket browser missing scan-status & reclaimable estimate (`REQ-047`)
- **TDS-204** The bucket browser must show, per bucket, a scan-status affordance (`not scanned` / `scanning` / `scanned`) and an estimated-reclaimable-space figure that is distinct from total bucket size. Until a bucket has been scanned, the reclaimable figure is shown as unknown/placeholder rather than substituting total bytes. Closes the gap where only asset count + total size are rendered. Ties `TDS-090`, `TDS-093`, `TDS-116`. (`REQ-047`)

### Partial / interrupted results discarded (`REQ-118`, `TDS-117`)
- **TDS-205** On scan cancellation or interruption, already-finalized partial results must be retained and presented under the scan-partial/interrupted contract (`TDS-117`) with a resume/continue affordance, instead of being discarded. Closes the gap where cancellation drops the accumulated partial result and routes to an empty "Scan cancelled" state. Ties `TDS-116`, `TDS-117`, `TDS-200`. (`REQ-118`)

### Removal preselection ignores confidence (`REQ-050`, `REQ-086`)
- **TDS-206** Removal preselection must be confidence-aware: an asset is pre-checked for deletion only where the group's confidence bucket is sufficient. Neutral / low-confidence groups must not pre-check removals, and must never pre-check **all** members of a group, so the UI never presents a probabilistic suggestion as a certainty. Closes the gap where `preCheckedIDs` is computed by set arithmetic independent of `confidenceBucket` (a neutral group with `keepID == nil` currently pre-checks every member). Ties `TDS-083`, `TDS-104`. (`REQ-050`, `REQ-086`)

### New user-feedback requirements (M4)
- **TDS-208** Screenshot and large-video junk detection must be **user-configurable, remaining ON by default** so `REQ-066`/`REQ-081` (and `TDS-084`–`TDS-088`, `TDS-173`) are preserved. A Settings-backed toggle lets the user opt out; when disabled, the pipeline produces no screenshot/large-video junk groups and pre-checks none for deletion. The detection logic itself is unchanged — only its inclusion becomes configurable. This requirement is additive and does not repudiate `REQ-066` or `REQ-081`. (`REQ-126`)
- **TDS-209** The home thumbnail grid must render assets incrementally as the library is fetched/loaded — first thumbnails appear promptly and more append as they arrive — rather than blocking on a full-library fetch behind a single loading spinner. Loading remains lazy, memory-bounded, and cancellable. Extends `TDS-192`, `TDS-194`; distinct from scan-time progressive results (`TDS-198`). (`REQ-127`)

### Milestone deliverable
- **TDS-207** Milestone 4 closes the verified `REQ-024`, `REQ-047`, `REQ-050`/`REQ-086`, and `REQ-118` implementation gaps found after M1–M3 sign-off, plus the new user-feedback requirements `REQ-126` and `REQ-127`, each with re-verifiable test coverage that would have caught the original miss.
