# Full Traceability Matrix — Photo Dedup

**Status:** Draft · **Date:** 2026-06-21

---

## Mapping Rules

- Each `REQ-*` item is mapped to one or more `TDS-*` items.
- `Owner` names the primary implementation surface, not every collaborator.
- `Milestone` is the earliest milestone in which meaningful implementation should exist.
- `Verification` points to the dominant verification style: unit, integration, UX review, or release checklist.

## Full Matrix

| PRD Requirement | Summary | TDS Mapping | Owner | Milestone | Verification |
|---|---|---|---|---|---|
| REQ-001 | Cleanup problem exists in large libraries | TDS-001, TDS-011, TDS-017 | Product / Core engine | M1 | Product review |
| REQ-002 | Apple feature is insufficient scope | TDS-014, TDS-015, TDS-017 | Product / Similarity | M2 | Product review |
| REQ-003 | Product must be safer and faster | TDS-010, TDS-091, TDS-099 | Product / UX | M2 | UX review |
| REQ-004 | Trust before throughput | TDS-005, TDS-010, TDS-124 | Product / UX | M1 | UX review |
| REQ-005 | Review is the product | TDS-018, TDS-089, TDS-091 | Review UX | M1 | UX review |
| REQ-006 | On-device by default | TDS-003, TDS-004, TDS-143, TDS-146 | Privacy / Core engine | M1 | Release checklist |
| REQ-007 | Win on scope not hidden automation | TDS-006, TDS-010, TDS-183, TDS-184 | Product / Architecture | M1 | Architecture review |
| REQ-008 | Fast path for easy wins | TDS-017, TDS-084, TDS-086, TDS-173 | Junk classifier | M1 | Integration |
| REQ-009 | Reclaim storage from duplicates and junk | TDS-014, TDS-017, TDS-093 | Core engine | M2 | Integration |
| REQ-010 | Out-deliver Apple on breadth and usability | TDS-014, TDS-015, TDS-018 | Product / UX | M2 | Product review |
| REQ-011 | Keep all analysis on-device | TDS-003, TDS-004, TDS-143 | Privacy / Core engine | M1 | Release checklist |
| REQ-012 | Ship freemium v1 | TDS-020, TDS-049, TDS-180 | Monetization | M3 | Integration |
| REQ-013 | App should feel safe, fast, worth paying for | TDS-105, TDS-124, TDS-131, TDS-132 | Product / UX | M3 | UX review |
| REQ-014 | No cloud or cross-device dedup in v1 | TDS-183 | Architecture | M1 | Release checklist |
| REQ-015 | No gallery management in v1 | TDS-186 | Product scope | M1 | Release checklist |
| REQ-016 | No background auto-cleanup | TDS-184, TDS-185 | Architecture | M1 | Release checklist |
| REQ-017 | No Android or iPad-first work | TDS-001 | Product scope | M1 | Release checklist |
| REQ-018 | No Photos Utilities integration assumption | TDS-011, TDS-181 | Product / Platform | M3 | Product review |
| REQ-019 | Do not replace Apple Photos browser | TDS-018, TDS-186 | Product / UX | M1 | UX review |
| REQ-020 | Primary user definition | TDS-001, TDS-018 | Product | M1 | Product review |
| REQ-021 | Panic cleaner user | TDS-105, TDS-173 | Product / UX | M1 | UX review |
| REQ-022 | Periodic organizer user | TDS-172, TDS-178 | Product / UX | M2 | UX review |
| REQ-023 | Privacy-sensitive user | TDS-003, TDS-143, TDS-146 | Privacy | M1 | Release checklist |
| REQ-024 | Show removable items quickly | TDS-105, TDS-108, TDS-116, TDS-201, TDS-202, TDS-203 | Performance / UX | M1 → M4 (reopened) | UX review + perf |
| REQ-025 | Help pick best photo | TDS-016, TDS-079, TDS-082 | Ranking engine | M2 | Unit + UX review |
| REQ-026 | Show space before commit | TDS-093, TDS-119, TDS-178 | Review projection | M2 | Integration |
| REQ-027 | Preserve user control | TDS-010, TDS-091, TDS-092 | Review UX | M1 | UX review |
| REQ-028 | Track time to first delete | TDS-125, TDS-131, TDS-134 | Observability | M3 | Event validation |
| REQ-029 | Track reclaimable space surfaced | TDS-093, TDS-128, TDS-129 | Observability / Summary | M2 | Event validation |
| REQ-030 | Track review-to-delete conversion | TDS-130, TDS-134, TDS-135 | Observability | M3 | Event validation |
| REQ-031 | Track free-to-paid conversion | TDS-132, TDS-133 | Monetization / Observability | M3 | Event validation |
| REQ-032 | Track retained usage | TDS-125, TDS-126, TDS-142 | Observability | M3 | Event validation |
| REQ-033 | Track crash-free sessions | TDS-126, TDS-127 | Observability / QA | M3 | Release checklist |
| REQ-034 | Track scan time per 1k assets | TDS-106, TDS-140 | Performance / Observability | M3 | Perf validation |
| REQ-035 | Track false-positive complaints | TDS-130, TDS-142 | Product analytics | M3 | Product review |
| REQ-036 | Track delete-cancel after grouped suggestions | TDS-131, TDS-135 | Observability | M3 | Event validation |
| REQ-037 | Track share-extension completion | TDS-153, TDS-181 | Share extension | M3 | Integration |
| REQ-038 | Track manual overrides | TDS-130 | Observability | M3 | Event validation |
| REQ-039 | Track permission/platform failure deletes | TDS-122, TDS-136, TDS-154 | Auth / Deletion | M3 | Integration |
| REQ-040 | Track abandonment on large groups | TDS-128, TDS-130, TDS-140 | Observability / UX | M3 | Product review |
| REQ-041 | Find near-duplicates and junk beyond Apple | TDS-014, TDS-015, TDS-017 | Core engine | M2 | Integration |
| REQ-042 | Keep analysis local | TDS-003, TDS-004, TDS-143 | Privacy | M1 | Release checklist |
| REQ-043 | Best-shot suggestion with override | TDS-079 to TDS-083, TDS-091 | Ranking / Review UX | M2 | Unit + UX review |
| REQ-044 | Show reclaimed space before delete | TDS-093, TDS-119 | Review projection | M2 | Integration |
| REQ-045 | Support share-sheet entry | TDS-008, TDS-057, TDS-153, TDS-181 | Share extension | M3 | Integration |
| REQ-046 | Grant full-library access flow | TDS-054, TDS-056, TDS-171 | Authorization | M1 | Integration |
| REQ-047 | Show Year/Month buckets with status | TDS-172, TDS-089, TDS-090, TDS-204 | Bucket browser | M1 → M4 (reopened) | Integration |
| REQ-048 | Analyze only selected bucket scope | TDS-055, TDS-064, TDS-172 | Asset scope / Pipeline | M1 | Integration |
| REQ-049 | Present duplicate / near-duplicate / junk groups | TDS-015, TDS-017, TDS-089 | Review projection | M2 | Integration |
| REQ-050 | Suggest keep candidates and preselect removals | TDS-079 to TDS-083, TDS-091, TDS-206, TDS-215 | Ranking / Review UX | M2 → M4 → M6 (reopened) | Unit + UX review |
| REQ-051 | Allow review and toggling | TDS-091, TDS-092, TDS-118, TDS-174 | Review UX | M1 | UX review |
| REQ-052 | Final summary with count, bytes, paywall state | TDS-090, TDS-093, TDS-119, TDS-178 | Review projection | M2 | Integration |
| REQ-053 | Explicit user confirmation | TDS-005, TDS-094, TDS-096 | Deletion orchestrator | M3 | Integration |
| REQ-054 | Native iOS confirmation dialog | TDS-005, TDS-099 | Deletion orchestrator | M3 | Integration |
| REQ-055 | Success moves assets to Recently Deleted | TDS-099, TDS-123, TDS-179 | Deletion orchestrator | M3 | Integration |
| REQ-056 | Share-sheet multi-select entry | TDS-008, TDS-054, TDS-181 | Share extension | M3 | Integration |
| REQ-057 | Analyze only provided selection | TDS-008, TDS-057, TDS-153, TDS-190 | Share extension | M3 | Integration |
| REQ-058 | Reuse same review/summary/delete semantics | TDS-089 to TDS-099, TDS-181 | Share extension / Review | M3 | Integration |
| REQ-059 | Handle denied and limited access | TDS-056, TDS-113, TDS-114, TDS-154 | Authorization | M1 | Integration |
| REQ-060 | Explain limited access consequence | TDS-124, TDS-154 | Authorization UX | M1 | UX review |
| REQ-061 | Offer retry/manage/continue options | TDS-113, TDS-114, TDS-124 | Authorization UX | M1 | UX review |
| REQ-062 | Full permission flow in MVP | TDS-054 to TDS-058, TDS-171 | Authorization | M1 | Integration |
| REQ-063 | Time-bucket browser in MVP | TDS-172 | Bucket browser | M1 | Integration |
| REQ-064 | Duplicate and near-duplicate detection in MVP | TDS-064 to TDS-078, TDS-175, TDS-176 | Similarity / Grouping | M2 | Integration |
| REQ-065 | Best-shot suggestion and overridable grid | TDS-079 to TDS-083, TDS-091, TDS-174, TDS-177 | Ranking / Review UX | M2 | Unit + UX review |
| REQ-066 | Screenshots and large videos in v1 | TDS-084 to TDS-088, TDS-173 | Junk classifier | M1 | Integration |
| REQ-067 | Batch delete with summary and safety messaging | TDS-093 to TDS-099, TDS-179 | Deletion / Summary | M3 | Integration |
| REQ-068 | Share Extension in MVP | TDS-181, TDS-190 | Share extension | M3 | Integration |
| REQ-069 | Freemium monetization in MVP | TDS-020, TDS-049 to TDS-053, TDS-180 | Monetization | M3 | Integration |
| REQ-070 | On-device privacy and labeling | TDS-143 to TDS-146 | Privacy / Release | M1 | Release checklist |
| REQ-071 | Blurry and document-like junk in v1.1 | TDS-029, TDS-084, TDS-087 | Junk classifier | Future | Unit + integration |
| REQ-072 | Optional high-accuracy mode | TDS-073, TDS-100 to TDS-104 | Similarity config | Future | Unit + perf |
| REQ-073 | Alternate swipe triage mode | TDS-089, TDS-091, TDS-118 | Review UX | Future | UX review |
| REQ-074 | Cross-device dedup future | TDS-183 | Future architecture | Future | ADR |
| REQ-075 | Cleanup reminders future | TDS-185 | Future product | Future | Product review |
| REQ-076 | Better video dedup future | TDS-029, TDS-071 | Similarity / Video | Future | Integration |
| REQ-077 | Album-aware suggestions future | TDS-022 to TDS-029 | Asset model | Future | Product review |
| REQ-078 | Time-bucket browser acceptance | TDS-105, TDS-172 | Bucket browser | M1 | Integration + perf |
| REQ-079 | Every deletion is inside visible group | TDS-006, TDS-076, TDS-089 | Grouping / Review | M2 | Integration |
| REQ-080 | Keep recommendation or neutral state | TDS-083, TDS-177 | Ranking engine | M2 | Unit |
| REQ-081 | Dedicated junk review classes | TDS-084 to TDS-088 | Junk classifier | M1 | Integration |
| REQ-082 | Summary shows count and bytes before paywall/delete | TDS-093, TDS-119, TDS-131 | Review projection | M2 | Integration |
| REQ-083 | Extension scope isolation | TDS-008, TDS-057, TDS-153, TDS-190 | Share extension | M3 | Integration |
| REQ-084 | Deterministic free-quota behavior | TDS-020, TDS-049, TDS-097, TDS-151 | Monetization | M3 | Unit + integration |
| REQ-085 | Never delete without explicit action | TDS-005, TDS-094 to TDS-099 | Deletion orchestrator | M3 | Integration |
| REQ-086 | Never present probabilistic suggestions as certainty | TDS-010, TDS-043, TDS-104, TDS-206 | Ranking / UX copy | M2 → M4 (reopened) | UX review |
| REQ-087 | Always allow unselect before deletion | TDS-091, TDS-092, TDS-118 | Review UX | M1 | UX review |
| REQ-088 | Always communicate Recently Deleted | TDS-099, TDS-123 | Review / Deletion UX | M3 | UX review |
| REQ-089 | Explain why photo is suggested | TDS-039, TDS-044, TDS-091 | Ranking / Review UX | M2 | UX review |
| REQ-090 | Use "safe to delete" carefully | TDS-010, TDS-104, TDS-124 | UX copy / Product | M2 | UX review |
| REQ-091 | Free users can scan and review all candidates | TDS-020, TDS-089, TDS-097 | Monetization / Review | M3 | Integration |
| REQ-092 | Paid unlock required beyond free quota | TDS-020, TDS-049, TDS-097, TDS-180 | Monetization | M3 | Integration |
| REQ-093 | 10 lifetime free deletes | TDS-050, TDS-151, TDS-180 | Monetization | M3 | Unit |
| REQ-094 | Supported price points | TDS-052, TDS-180 | Monetization | M3 | Product review |
| REQ-095 | Paywall at pre-delete summary | TDS-119, TDS-120, TDS-131, TDS-132 | Monetization / Review | M3 | Integration |
| REQ-096 | Free tier must prove value | TDS-089, TDS-097 | Product / Monetization | M3 | Product review |
| REQ-097 | Paywall must not interrupt scanning/review | TDS-116, TDS-118, TDS-120 | Monetization / UX | M3 | UX review |
| REQ-098 | Lifetime pricing rationale | TDS-020, TDS-053 | Monetization | M3 | Product review |
| REQ-099 | iOS always shows delete dialog | TDS-005, TDS-099 | Deletion orchestrator | M3 | Integration |
| REQ-100 | Recently Deleted semantics | TDS-099, TDS-123 | Deletion orchestrator | M3 | Integration |
| REQ-101 | No unsupported Photos UI insertion | TDS-011, TDS-181 | Platform / Product | M3 | Release checklist |
| REQ-102 | Background and extension budgets constrain scans | TDS-107, TDS-108, TDS-112, TDS-164 | Performance / Extension | M3 | Perf validation |
| REQ-103 | Limited permission reduces coverage | TDS-056, TDS-113, TDS-114, TDS-154 | Authorization | M1 | Integration |
| REQ-104 | False positives are major trust risk | TDS-010, TDS-083, TDS-150 | Ranking / Product | M2 | Unit + UX review |
| REQ-105 | Paywall timing may hurt conversion | TDS-131, TDS-132 | Monetization / Product | M3 | Product review |
| REQ-106 | Large libraries may feel slow | TDS-105 to TDS-112 | Performance | M2 | Perf validation |
| REQ-107 | Decide explanation labels | TDS-044 | Ranking / UX | M2 | Product review |
| REQ-108 | Decide collapsed vs expanded groups | TDS-089, TDS-091, TDS-118 | Review UX | M2 | UX review |
| REQ-109 | Decide keep-all affordance | TDS-091, TDS-118 | Review UX | M1 | UX review |
| REQ-110 | Define minimum device performance target | TDS-105 to TDS-107 | Performance | M1 | Release checklist |
| REQ-111 | No fully automatic cleanup | TDS-184 | Architecture | M1 | Release checklist |
| REQ-112 | No proactive background scanning | TDS-185 | Architecture | M1 | Release checklist |
| REQ-113 | No social/cloud/server-backed processing | TDS-183, TDS-143 | Architecture / Privacy | M1 | Release checklist |
| REQ-114 | No non-iPhone-first optimization | TDS-001 | Product scope | M1 | Release checklist |
| REQ-115 | No gallery management | TDS-186 | Product scope | M1 | Release checklist |
| REQ-116 | Acceptance mirrored in specs and tests | TDS-165 to TDS-170, TDS-187 | QA / Architecture | M1 | Checklist |
| REQ-117 | Thresholds defined well enough to avoid invention | TDS-100 to TDS-104, TDS-188 | Similarity config | M2 | Unit + checklist |
| REQ-118 | Permission/failure/paywall states explicitly designed | TDS-113 to TDS-124, TDS-189, TDS-205 | UX / Architecture | M1-M3 → M4 (reopened) | UX review |
| REQ-119 | Trust language reviewed with UX | TDS-124, TDS-146 | Product / UX | M2 | UX review |
| REQ-120 | Photos-style thumbnail home grid | TDS-192, TDS-194 | Bucket browser / Review UX | M1 | Integration + UX review |
| REQ-121 | Day / Week / Month / Year filters | TDS-193, TDS-172 | Bucket browser | M1 | Unit + integration |
| REQ-122 | Select whole bucket or individual assets | TDS-195, TDS-091, TDS-092 | Review UX | M1 | Unit + UX review |
| REQ-123 | Pinch-to-zoom grid density | TDS-196, TDS-100, TDS-103 | Review UX / Config | M1 | UX review |
| REQ-124 | Override kept photo at accept stage | TDS-197, TDS-091, TDS-092, TDS-083 | Ranking / Review UX | M2 | Unit + UX review |
| REQ-125 | Progressive per-cluster scan results | TDS-198, TDS-199, TDS-200, TDS-108, TDS-201, TDS-202, TDS-203 | Pipeline / Review UX | M2 → M4 (reopened) | Integration + perf |
| REQ-126 | Screenshot/large-video junk detection configurable (on by default; preserves REQ-066/081) | TDS-208, TDS-084 to TDS-088, TDS-173 | Junk classifier / Settings | M4 | Unit + UX review |
| REQ-127 | Incremental home-grid photo loading at app open | TDS-209, TDS-192, TDS-194 | Bucket browser / Library | M4 | Integration + perf |
| REQ-128 | Accept the best copy by default in results | TDS-215, TDS-206, TDS-079 to TDS-083, TDS-091, TDS-124, TDS-210 | Ranking / Review UX | M4 (claimed) → M6 (reopened) | Unit + UX review |
| REQ-129 | Foldable time buckets (tap header to expand/fold) | TDS-211, TDS-192, TDS-193, TDS-195, TDS-196 | Bucket browser | M5 | Unit + UX review |
| REQ-130 | Persistent per-bucket metadata cache + incremental reconcile | TDS-212, TDS-059 to TDS-063, TDS-110, TDS-194 | Library / Bucket browser | M5 | Unit + integration |
| REQ-131 | Async loading keeps app responsive | TDS-213, TDS-111, TDS-194, TDS-209 | Library / Performance | M5 | Integration + perf |

## Coverage Notes

- All 131 `REQ-*` items are mapped at least once in this matrix (`REQ-126`, `REQ-127` added from §16 user feedback, 2026-06-22; `REQ-128`–`REQ-131` added from §16 user feedback, 2026-06-22).
- Future-scoped items remain intentionally mapped to architectural placeholders or explicit non-requirements where appropriate.
- This file should be updated whenever a new `REQ-*` or `TDS-*` identifier is added.
- **M4 reopenings (verification, 2026-06-22):** Post-M3 verification against the running app found four requirements marked complete that are not actually delivered. They are reopened under Milestone 4 with new tightening TDS items (`TDS-201`–`TDS-207`, tds.md §17): `REQ-024`/`REQ-125` (progressive results emit only after full ingest — blank-screen wait persists), `REQ-047` (no per-bucket scan-status or reclaimable estimate), `REQ-050`/`REQ-086` (removal preselection ignores confidence; neutral groups pre-check all members), and `REQ-118`/`TDS-117` (partial results discarded on cancel/interrupt). Prior `[x]` task status for `TASK-M2-010` is superseded by `TASK-M4-001`. M4 also carries two new §16 user-feedback requirements: `REQ-126` (junk detection user-configurable, on by default — preserves `REQ-066`/`REQ-081`) and `REQ-127` (incremental home-grid loading at app open).
- **M5 user-feedback requirements (2026-06-22):** §16 added `REQ-128`–`REQ-131`. `REQ-128` (accept the best copy by default) is verified as **already satisfied** by M4 confidence-aware preselection (`TDS-206`) over best-shot ranking and the overridable review projection (`TDS-210`); it carries regression-guard coverage but no new task. `REQ-129` (foldable time buckets), `REQ-130` (persistent per-bucket metadata cache with incremental reconciliation), and `REQ-131` (async, responsive loading) are new and scoped to **Milestone 5** under tightening TDS items (`TDS-210`–`TDS-214`, tds.md §18).

## M6 Task Attribution Index

| TDS | Description | Owning task | Verification |
|---|---|---|---|
| TDS-215 | Gate preselection + default keep on similarity confidence, not ranking margin | TASK-M6-001 | Similar-quality duplicate group → default keep + non-keeps pre-checked; low-similarity group → no preselection |
| TDS-216 | M6 milestone deliverable (closes REQ-128/REQ-050 default-accept gap) | M6 | Corrected ConfidencePreselectionTests + full suite green |

**M6 reopening (verification, 2026-06-23):** A user reported `REQ-128` ("accept the best copy by default") does not work — the user must manually pick a copy to keep. Verification confirmed the gap: `AnalysisEngine.buildDuplicateGroups` derives the preselection `confidenceBucket` from the **best-shot ranking margin** (`topQuality − secondQuality`), so near-identical duplicates (equal-quality copies — the core case) fall to `.neutral`, nulling the keep and emptying `preCheckedIDs`. This conflates ranking with grouping (`TDS-009`/`TDS-191`). The earlier `TDS-210` assessment that `REQ-128` was already satisfied was incorrect and is superseded by `TDS-215`/`TDS-216` (tds.md §19). `REQ-128` and `REQ-050` are reopened under Milestone 6. The `REQ-086` neutral guard for genuinely low-similarity-confidence groups is preserved.

## M5 Task Attribution Index

| TDS | Description | Owning task | Verification |
|---|---|---|---|
| TDS-210 | Accept best copy by default (already satisfied; regression guard) | — (REQ-128, no new task) | ConfidencePreselectionTests / KeepOverrideTests still green |
| TDS-211 | Foldable time buckets (presentation-only; never alters selection/analysis) | TASK-M5-001 | Fold toggle test; selection/analysis unchanged across fold |
| TDS-212 | Persistent per-bucket metadata cache + incremental reconcile | TASK-M5-002 | Launch hydrates from cache; diff detects new/removed/changed |
| TDS-213 | Async loading keeps UI responsive | TASK-M5-003 | Main-thread not blocked > one frame during load; cancellation honored |
| TDS-214 | M5 milestone deliverable | M5 | All M5 tasks green |

## M4 Task Attribution Index

| TDS | Description | Owning task | Verification |
|---|---|---|---|
| TDS-201 | Interleave clustering with ingest sub-batches; emit before full ingest | TASK-M4-001 | Progressive/perf test: first group emitted mid-ingest |
| TDS-202 | Deterministic, burst-safe finalization during incremental emit | TASK-M4-001 | Determinism test across sub-batch boundaries |
| TDS-203 | REQ-024 measured by time-to-first-group, not "before finished" | TASK-M4-001 | Perf assertion on multi-sub-batch fixture |
| TDS-204 | Per-bucket scan-status + estimated reclaimable space | TASK-M4-002 | Bucket browser integration/UX test |
| TDS-205 | Retain partial results on cancel/interrupt (TDS-117) | TASK-M4-003 | Cancel-mid-stream retains partial groups |
| TDS-206 | Confidence-aware removal preselection | TASK-M4-004 | Neutral group pre-checks no removals |
| TDS-208 | Junk detection configurable, on by default (preserves REQ-066/081) | TASK-M4-005 | Default on; no junk groups when user toggles off |
| TDS-209 | Incremental home-grid photo loading | TASK-M4-006 | Grid renders before full fetch completes |
| TDS-207 | M4 milestone deliverable | M4 | All M4 tasks green |

---

## M3 Task Attribution Index

This section attributes specific TDS items to their owning M3 tasks, supplementing the matrix rows above.

### TASK-M3-004 — Share Extension handoff and scoped review flow

| TDS | Description | Owner | Verification |
|---|---|---|---|
| TDS-008 | Share-extension sessions scoped only to provided assets | TASK-M3-004 | ShareExtensionIntegrationTests |
| TDS-057 | Must never widen scope to full library | TASK-M3-004 | ShareExtensionIntegrationTests |
| TDS-153 | Share-extension scoped analysis flow | TASK-M3-004 | ShareExtensionIntegrationTests |
| TDS-181 | Share extension milestone deliverable | TASK-M3-004 | Integration + passing tests |
| TDS-190 | Share-extension scoping tested separately from full-library scanning | TASK-M3-004 | ShareExtensionIntegrationTests.swift (dedicated file) |

### TASK-M3-005 — Privacy-preserving observability events and dimensions

| TDS | Description | Owner | Verification |
|---|---|---|---|
| TDS-125 | Scan started event | TASK-M3-005 | ObservabilityTests.testScanStartedEmittedByEngine |
| TDS-126 | Scan completed event | TASK-M3-005 | ObservabilityTests.testScanCompletedEmittedAfterFinishedPhase |
| TDS-127 | Scan failed event | TASK-M3-005 | ObservabilityTests.testAllThirteenEventsAreLoggable |
| TDS-128 | Group count produced | TASK-M3-005 | ObservabilityTests.testAllThirteenEventsAreLoggable |
| TDS-129 | Junk count produced | TASK-M3-005 | ObservabilityTests.testAllThirteenEventsAreLoggable |
| TDS-130 | Review override performed | TASK-M3-005 | ObservabilityTests + ReviewViewModel.setKeep wire |
| TDS-131 | Delete summary shown | TASK-M3-005 | ObservabilityTests + DeleteSummaryView.onAppear wire |
| TDS-132 | Paywall shown | TASK-M3-005 | ObservabilityTests + ReviewViewModel.confirmDelete wire |
| TDS-133 | Purchase completed | TASK-M3-005 | ObservabilityTests + PaywallView purchase callback |
| TDS-134 | Delete confirmed | TASK-M3-005 | ObservabilityTests + ReviewViewModel.confirmDelete wire |
| TDS-135 | Delete canceled | TASK-M3-005 | ObservabilityTests + ReviewViewModel.cancelDelete |
| TDS-136 | Delete failed | TASK-M3-005 | ObservabilityTests + ReviewViewModel.confirmDelete catch block |
| TDS-137 | Entry source dimension (.fullLibrary / .shareExtension) | TASK-M3-005 | ObservabilityTests.testSixDimensionTypesAreCoverable |
| TDS-138 | Asset scope size dimension (bucketed Int) | TASK-M3-005 | ObservabilityTests.testSixDimensionTypesAreCoverable |
| TDS-139 | Bucket type dimension (.day / .week / .month / .year / .shareExtension) | TASK-M3-005 | ObservabilityTests.testSixDimensionTypesAreCoverable |
| TDS-140 | Scan duration bucket dimension | TASK-M3-005 | ObservabilityTests.testSixDimensionTypesAreCoverable |
| TDS-141 | Entitlement state dimension | TASK-M3-005 | ObservabilityTests.testSixDimensionTypesAreCoverable |
| TDS-142 | App version and threshold config version dimension | TASK-M3-005 | ObservabilityTests.testSixDimensionTypesAreCoverable |
| TDS-143 | No remote transmission of asset bytes | TASK-M3-005 | ObservabilityLogger no-op body; ObservabilityTests.testNoRawStringOnEventsOrNumericDimensions |
| TDS-144 | No logging of sensitive filenames or thumbnails | TASK-M3-005 | Type-system enforcement; ObservabilityTests.testNoRawStringOnEventsOrNumericDimensions |
| TDS-145 | Analytics must avoid reconstructable personal content | TASK-M3-005 | Type-system enforcement; all event/dimension values are typed enums or scalars |
| TDS-182 | Observability and performance tuning milestone deliverable | TASK-M3-005 | Closes with ObservabilityLogger + passing ObservabilityTests |

### TASK-M3-006 — Extension/runtime budget validation and large-library performance

| TDS | Description | Owner | Verification |
|---|---|---|---|
| TDS-107 | Memory headroom during scan | TASK-M3-006 | PerformanceBaselineTests.testExtensionMemoryCeiling |
| TDS-108 | Progressive results (extension path uses same streaming config) | TASK-M3-006 | PerformanceBaselineTests.testExtensionMemoryCeiling |
| TDS-112 | CI performance budget | TASK-M3-006 | PerformanceBaselineTests — all tests pass within CI budgets |
| TDS-164 | Extension runtime pressure | TASK-M3-006 | PerformanceBaselineTests.testExtensionMemoryCeiling (500 assets, no Vision, 30s budget) |

### TASK-M3-007 — Release-readiness pass against PRD/TDS checklists

| TDS | Description | Owner | Evidence |
|---|---|---|---|
| TDS-165 | Every milestone maps back to PRD requirements | TASK-M3-007 | full-traceability-matrix.md (this file) |
| TDS-166 | PRD scope items map to owning module | TASK-M3-007 | Matrix Owner column |
| TDS-167 | Each acceptance criterion maps to one or more tests | TASK-M3-007 | Matrix Verification column |
| TDS-168 | Each threshold-backed behavior maps to config + regression coverage | TASK-M3-007 | thresholds-v1.json + PerformanceBaselineTests |
| TDS-169 | Each failure state maps to a technical trigger and fallback | TASK-M3-007 | PhotoAuthStatus + ReviewViewModel.deleteError |
| TDS-170 | Lightweight traceability table maintained | TASK-M3-007 | This file |
| TDS-171 | Authorization + asset ingestion milestone deliverable | M1 complete | AuthorizationStateTests |
| TDS-172 | Year / Month bucket browser milestone deliverable | M1 complete | BucketingTests |
| TDS-173 | Screenshot and large-video junk detection milestone deliverable | M1 complete | ExplanationTagTests |
| TDS-174 | Review UI skeleton milestone deliverable | M1 complete | ReviewSelectionTests |
| TDS-175 | Candidate generation + similarity scoring milestone deliverable | M2 complete | AnalysisEngineTests |
| TDS-176 | Group formation milestone deliverable | M2 complete | AnalysisEngineTests |
| TDS-177 | Best-shot recommendation milestone deliverable | M2 complete | ExplanationTagTests |
| TDS-178 | Delete summary milestone deliverable | M2 complete | ReviewSelectionTests |
| TDS-179 | Deletion orchestration milestone deliverable | M3 complete (TASK-M3-001) | EntitlementsGatingTests |
| TDS-180 | Freemium quota and paywall milestone deliverable | M3 complete (TASK-M3-002) | EntitlementsGatingTests |
| TDS-181 | Share extension milestone deliverable | TASK-M3-004 | ShareExtensionIntegrationTests |
| TDS-182 | Observability and performance tuning milestone deliverable | TASK-M3-005 | ObservabilityTests |
| TDS-183 | No server-backed inference or cloud-assisted duplicate detection | TASK-M3-007 | Grep confirms zero network calls; no URLSession in production pipeline |
| TDS-184 | No automatic deletion without review | TASK-M3-007 | DeleteSummaryView requires explicit tap on "Delete N Photos" button |
| TDS-185 | No required background full-library scanning in v1 | TASK-M3-007 | No BGTask or background modes registered |
| TDS-186 | No full photo-management feature set beyond cleanup | TASK-M3-007 | No album creation/editing, no rename, no move — app scope is scan + delete |
| TDS-187 | All invariants reflected in code structure and tests | TASK-M3-007 | AnalysisEngine, ReviewViewModel, Store, AppGroupBridge are separate types |
| TDS-188 | Threshold config exists as named versioned artifact | TASK-M3-007 | config/thresholds-v1.json; loaded by Thresholds.swift |
| TDS-189 | Failure states have explicit UI and technical handling | TASK-M3-007 | PhotoAuthStatus denied/limited → PermissionView; deleteError → DeleteSummaryView error label |
| TDS-190 | Share-extension scoping tested separately from full-library scanning | TASK-M3-004 | ShareExtensionIntegrationTests.swift (dedicated file, separate from ScopeIsolationTests) |
| TDS-191 | Ranking, grouping, deletion, and monetization are separate responsibilities | TASK-M3-007 | QualityScore/KeepRecommendation (ranking), AnalysisEngine (grouping), ReviewViewModel.confirmDelete (deletion), Store (monetization) |
