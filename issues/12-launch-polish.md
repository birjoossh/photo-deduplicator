# 12 — Launch polish

**Type:** AFK (App Store submission itself is a separate manual step)

## What to build

Bring the app to launch quality. Polish permission and empty states, run a
performance pass on a large library (no out-of-memory, smooth UI via background
analysis), add the App Store privacy "no data collected" nutrition label, and
prepare App Store metadata/screenshots.

## Acceptance criteria

- [ ] Denied / limited / empty (no duplicates found) states are handled with clear UI
- [ ] A full scan on a large library (tens of thousands of assets) completes without OOM and keeps the UI responsive
- [ ] First-scan time and incremental re-scan time are measured and acceptable
- [ ] App Store privacy nutrition label declares "no data collected"
- [ ] App Store metadata and screenshots are prepared
- [ ] No analysis or photo data leaves the device (verified)

## Blocked by

- 06 — Junk v1: screenshots + large videos
- 09 — StoreKit paywall gating bulk delete
- 11 — Share Extension handoff to main app
