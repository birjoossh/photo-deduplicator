# 04 — Batch delete + summary + Recently Deleted

**Type:** AFK

## What to build

Close the core product loop: turn the user's selections into an actual deletion.
Present a summary screen (total photos to delete + space to be freed), and on
confirmation perform a single batched PhotoKit deletion of all checked assets,
which triggers the one system confirmation dialog. Deleted assets go to the OS
"Recently Deleted" album (30-day undo) — surface this to the user as the safety
net. No custom in-app trash.

## Acceptance criteria

- [ ] A summary screen shows total count and estimated space to be freed before deletion
- [ ] Confirming performs ONE `PHPhotoLibrary.performChanges` call deleting all checked assets (single OS prompt)
- [ ] The completion handler updates the UI (removes deleted items, refreshes totals) and handles user cancellation of the OS prompt gracefully
- [ ] Messaging informs the user that deleted photos remain recoverable in Recently Deleted for 30 days
- [ ] After deletion, the bucket reflects the freed space / reduced counts

## Blocked by

- 03 — Best-shot pre-selection + manual override + running totals
