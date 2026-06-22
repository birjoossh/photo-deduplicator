# 06 — Junk v1: screenshots + large videos

**Type:** AFK

## What to build

Add the first "junk" cleanup categories on top of the existing review+delete
flow: screenshots (detected via `PHAssetMediaSubtype.photoScreenshot`) and large
videos (detected via asset resource byte size above a threshold). These appear
as their own categories alongside duplicate groups, each reusing the same grid
review, running totals, and batch-delete path.

These are the cheap, high-volume junk wins that justify the app over Apple's
native dedup. (Blur and text/receipt detection are deferred to v1.1.)

## Acceptance criteria

- [ ] Screenshots are detected and shown as a dedicated review category
- [ ] Videos above a size threshold are detected and shown as a dedicated category (with per-item size)
- [ ] Both categories use the existing selection + running-total + batch-delete flow
- [ ] The size threshold for "large video" is a centralized, tunable constant
- [ ] Categories appear in scan results only when matching assets exist in the scanned scope

## Blocked by

- 04 — Batch delete + summary + Recently Deleted
