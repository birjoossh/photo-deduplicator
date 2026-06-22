# Spec Verification Report — Photo Dedup (Reclaim)

**Status:** Verification run · **Date:** 2026-06-21 · **Mode:** spec-driven (REQ/TDS traceability)
**Companion to:** `prd.md`, `tds.md`, `full-traceability-matrix.md`, `implementation-plan.md`

This report runs the verification workflow against the current mid-project codebase:
every in-scope `REQ-*` is traced to its implementing artifact and test, and the
two test suites are executed as live evidence. It is intentionally honest about
gaps the newly-formalized spec introduces beyond the original 12 issues.

---

## 1. Workflow run (live evidence)

| Step | Command | Result |
|---|---|---|
| Engine unit tests | `cd DedupEngine && swift test` | **31 passed, 0 failures** |
| App unit + integration tests | `xcodebuild test -scheme Reclaim` | **36 passed, 0 failures** |
| App + Share Extension build | `xcodebuild build -scheme Reclaim` | **BUILD SUCCEEDED** |
| Privacy claim (REQ-011/TDS-004/143) | grep for `URLSession`/sockets/http | **no networking anywhere**; `isNetworkAccessAllowed=false` |

Total: **67 automated tests green.**

## 2. Verdict

- **Core v1 product loop (M1–M2 + most of M3): IMPLEMENTED & TESTED.** Auth →
  buckets → scoped scan → dHash+Vision grouping → best-shot preselect → override →
  summary → single batched delete → Recently Deleted; freemium quota gating;
  share-extension handoff (conditional-go fallback).
- **The formalized spec adds requirements the original 12 issues did not cover.**
  Five are genuine in-scope gaps (Section 4): observability, neutral/confidence
  ranking, versioned thresholds, explanation tags, and the explicit
  CandidatePair/per-method-score model. Four are open product decisions
  (Section 5) that gate correct implementation of some gaps.

Legend: ✅ done & tested · 🟢 done (no dedicated test) · 🟡 partial · ❌ missing (in-scope) · ⏭️ future (correctly deferred) · 📋 manual/release/UX · ❔ open decision

## 3. Full requirement traceability

### Problem / principles / goals (REQ-001…019)
| REQ | Status | Evidence / note |
|---|---|---|
| 001–003 | 📋 | Product framing; no code. |
| 004 Trust before throughput | 🟢 | Review-first flow; no silent action. |
| 005 Review is the product | ✅ | `GroupReviewView`, `ReviewViewModel`. |
| 006/011 On-device | ✅ | No networking; `PhotoKitLibraryService` net off; `PrivacyInfo.xcprivacy`. |
| 007 Win on scope | 🟢 | Near-dup + junk beyond Apple. |
| 008 Fast path easy wins | ✅ | Junk categories `AnalysisEngine`. |
| 009/010/012/013 Goals | 🟢 | Freemium `Store`; scope delivered. |
| 014–019 Non-goals | ✅ | Correctly absent (no cloud/gallery/iPad/Utilities). |

### Users & JTBD (REQ-020…027)
| REQ | Status | Evidence |
|---|---|---|
| 020–023 Personas | 📋 | Product. |
| 024 Show removable fast | 🟢 | Scan + grid. |
| 025 Pick best photo | ✅ | `QualityScore` + best-shot tests. |
| 026 Space before commit | ✅ | Running totals + `DeleteSummaryView`. |
| 027 Preserve control | ✅ | Toggle + keep-≥1 tests. |

### Success metrics (REQ-028…040)
| REQ | Status | Evidence / gap |
|---|---|---|
| 028–040 Tracking metrics | ❌ | **GAP A — no observability layer** (TDS-021,125-142). No events emitted. `AnalysisEngine.Telemetry` exists only for cache instrumentation, not product analytics. |

### Value prop & flows (REQ-041…061)
| REQ | Status | Evidence |
|---|---|---|
| 041 Near-dup + junk | ✅ | `AnalysisEngine` + tests. |
| 042 Local analysis | ✅ | See 006. |
| 043 Best-shot + override | 🟡 | Override ✅; **no neutral state (GAP B)**. |
| 044 Show reclaim before delete | ✅ | `DeleteSummaryView`. |
| 045 Share-sheet entry | 🟢 | `ShareViewController` + `AppModel`. |
| 046 Full-access flow | ✅ | `PermissionView`, `requestAuthorization`. |
| 047 Buckets w/ status | 🟡 | Count + size ✅; per-bucket scan-status badge not shown. |
| 048 Scoped bucket analysis | ✅ | `LibraryViewModel.assets(in:)` → scan. |
| 049 Present groups | ✅ | `GroupReviewView`. |
| 050 Preselect by confidence | 🟡 | Preselects all non-keep regardless of confidence (no confidence model). |
| 051 Review/toggle | ✅ | `ReviewViewModel` tests. |
| 052 Final summary | ✅ | `DeleteSummaryView`. |
| 053/054 Explicit confirm + iOS dialog | ✅ | `performChanges`. |
| 055 Recently Deleted | ✅ | Messaging + outcome handling. |
| 056–058 Share-sheet scoped reuse | 🟢 | `SharedScanFlowView` reuses review flow. |
| 059–061 Permission recovery | 🟡 | Denied/limited screens ✅; **no dedicated downgrade/recovery integration test (TDS-154)**. |

### Scope by version (REQ-062…077)
| REQ | Status | Evidence |
|---|---|---|
| 062–070 v1 MVP | ✅ | All implemented & tested. |
| 071–077 v1.1 / future | ⏭️ | Correctly deferred. |

### Feature acceptance (REQ-078…084)
| REQ | Status | Evidence |
|---|---|---|
| 078 Bucket browser | 🟡 | Empty buckets excluded ✅ (`Bucketing`); perf target undefined (REQ-110). |
| 079 Deletion inside visible group | ✅ | `ReviewGroup`; nothing auto-deletes. |
| 080 Keep rec or neutral | 🟡 | **GAP B — always picks a max; no neutral.** |
| 081 Junk classes | ✅ | Engine junk tests. |
| 082 Summary count+bytes pre-paywall | ✅ | `DeleteSummaryView` + gating. |
| 083 Extension scope isolation | 🟡 | Implemented; **no dedicated isolation test (TDS-190) — GAP F**. |
| 084 Deterministic quota | ✅ | `Entitlements` tests. |

### Trust & safety (REQ-085…090)
| REQ | Status | Evidence |
|---|---|---|
| 085 No delete w/o explicit+dialog | ✅ | `performChanges`. |
| 086 No probabilistic-as-certainty | 🟡 | **GAP B** — definitive "Keep" badge, no confidence/neutral. |
| 087 Unselect before delete | ✅ | Toggle tests. |
| 088 Communicate Recently Deleted | ✅ | Summary copy. |
| 089 Explain why suggested | ❌ | **GAP D — no explanation tags** (TDS-039/044/091). |
| 090 "Safe to delete" copy careful | ✅ | Phrase not used. |

### Monetization (REQ-091…098)
| REQ | Status | Evidence |
|---|---|---|
| 091–098 | ✅ | `Store`, `Entitlements`, `.storekit`, paywall at summary; quota=10; prices set; tests. |

### Platform limits (REQ-099…103)
| REQ | Status | Evidence |
|---|---|---|
| 099/100 iOS dialog + Recently Deleted | ✅ | PhotoKit. |
| 101 No unsupported Photos UI | ✅ | Share sheet only. |
| 102 Budget-constrained scans | 🟡 | Lightweight extension + downscale; no explicit budget/perf enforcement. |
| 103 Limited reduces coverage | ✅ | `LimitedAccessBanner`; scans with `.limited`. |

### Risks & open questions (REQ-104…110)
| REQ | Status | Evidence |
|---|---|---|
| 104 False-positive risk | 🟢 | Vision stage-2 mitigation (tied to GAP B). |
| 105 Paywall timing | 📋 | DECISIONS rationale. |
| 106 Large-library slowness | 🟡 | Mitigated by design; **no measured target — GAP G**. |
| 107 Explanation labels | ❔ | Open decision (gates GAP D). |
| 108 Collapsed vs expanded groups | ❔ | Open decision; currently expanded. |
| 109 Keep-all affordance | ❔ | Open decision; no explicit control. |
| 110 Min perf target | ❔ | Open decision; **undefined — GAP G**. |

### Out of scope & readiness (REQ-111…119)
| REQ | Status | Evidence |
|---|---|---|
| 111–115 Out of scope | ✅ | Correctly absent. |
| 116 Acceptance mirrored in tests | 🟡 | Most yes; observability/edge-cases not. |
| 117 Thresholds avoid invention | 🟡 | Centralized `Thresholds`; **not versioned — GAP C**. |
| 118 States explicitly designed | 🟡 | Most states ✅; partial/interrupted (TDS-117) + delete-failed minimal. |
| 119 Trust language UX review | 📋 | Pending UX review. |

## 4. In-scope gaps (prioritized backlog)

| ID | Gap | REQ / TDS | Milestone | Effort |
|---|---|---|---|---|
| **A** | **Observability/analytics event layer** (local, privacy-safe) — scan/group/junk/summary/paywall/delete events + dimensions | REQ-028–040; TDS-021,125-142,145 | M3 | M |
| **B** | **Neutral best-shot + confidence buckets** — `KeepRecommendation{high/med/low/neutral}`, emit neutral when no clear winner; UI reflects uncertainty | REQ-080,086,104; TDS-040-044,083,104 | M2 | M |
| **C** | **Versioned threshold config** — add `version` to `Thresholds` (or `thresholds-v1.json`); assert in tests | REQ-117; TDS-101,188; plan #1 | M2 | S |
| **D** | **Explanation tags** — `sharper`/`higher-resolution`/`screenshot`/`large-video` rationale on recommendations & junk | REQ-089; TDS-039,044,091; plan #2 | M2 | S |
| **E** | **Explicit `CandidatePair` + per-method scores** — model pairwise stage with recorded scores (separates candidate-gen/similarity/grouping per TDS-191) | TDS-030-034,072 | M2 | M |
| **F** | **Missing dedicated tests** — share-extension scope isolation (TDS-190), permission downgrade/recovery (TDS-154), edge-case matrix TDS-157-164 | REQ-083,059; TDS-154,190 | M1-M3 | M |
| **G** | **Performance target + measurement** — define scan-time/1k-asset target, add a perf check | REQ-106,110; TDS-105-108,140 | M1 | S |

## 5. Open product decisions (block correct implementation of some gaps)
- **REQ-107** Explanation labels yes/no + wording (gates Gap D).
- **REQ-108** Large groups collapsed vs expanded by default.
- **REQ-109** Explicit "keep all" affordance at group/bucket level.
- **REQ-110** Minimum device performance target (gates Gap G).

## 6. Recommendation
The product loop is correct and test-covered. To reach full spec compliance,
address gaps in order **C → B/D → E → A → F/G** (cheap-and-foundational first:
versioned thresholds and confidence/neutral ranking unblock the trust-related
requirements that are the spec's stated core value). Gaps D and G need the
Section-5 decisions first.
