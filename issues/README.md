# Issues — Photo Deduplicator

Tracer-bullet vertical slices derived from `prd.md` and `tds.md`. Each slice cuts
end-to-end (PhotoKit → engine → persistence → UI → delete) and is demoable on its
own. Listed in dependency order.

| # | Slice | Type | Blocked by |
|---|-------|------|------------|
| 01 | [Walking skeleton: photo access + bucket browser](01-walking-skeleton-bucket-browser.md) | AFK | — |
| 02 | [Scan a bucket → see duplicate groups (dHash engine)](02-scan-bucket-duplicate-groups.md) | AFK | 01 |
| 03 | [Best-shot pre-selection + manual override + totals](03-best-shot-preselection.md) | AFK | 02 |
| 04 | [Batch delete + summary + Recently Deleted](04-batch-delete-summary.md) | AFK | 03 |
| 05 | [Incremental re-scan: SwiftData cache + ChangeObserver](05-incremental-rescan-cache.md) | AFK | 02 |
| 06 | [Junk v1: screenshots + large videos](06-junk-screenshots-large-videos.md) | AFK | 04 |
| 07 | [Near-dup precision: Vision Stage-2 confirmation](07-vision-stage2-precision.md) | AFK | 02 |
| 08 | [Identity & monetization decisions](08-identity-monetization-decisions.md) | HITL | — |
| 09 | [StoreKit paywall gating bulk delete](09-storekit-paywall.md) | AFK | 04, 08 |
| 10 | [Share Extension feasibility spike](10-share-extension-spike.md) | HITL | 01, 08 |
| 11 | [Share Extension handoff to main app](11-share-extension-handoff.md) | AFK | 10, 02 |
| 12 | [Launch polish](12-launch-polish.md) | AFK | 06, 09, 11 |

**Dependency graph:** `01 → 02 → 03 → 04`; `02 → 05`; `02 → 07`; `04 → 06`;
`08 + 04 → 09`; `08 + 01 → 10 → 11` (and `02 → 11`); `06 + 09 + 11 → 12`.

**Suggested start:** 01 (walking skeleton) and 08 (decisions) can begin in
parallel immediately. The core loop is 01 → 02 → 03 → 04.
