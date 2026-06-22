# 09 — StoreKit paywall gating bulk delete

**Type:** AFK

## What to build

Implement the freemium model with StoreKit 2. Scanning and viewing detected
duplicates/junk (including the "space you could free" total) stay free. The
bulk-delete action is gated by an entitlement check according to the free-tier
policy decided in issue 08. Offer monthly subscription, annual subscription, and
a lifetime unlock; support restore purchases. The paywall is presented at the
pre-delete summary screen.

Verify with StoreKit Testing / sandbox.

## Acceptance criteria

- [ ] Scanning and viewing results (and the reclaimable-space total) work without purchase
- [ ] Bulk delete is gated per the free-tier policy from issue 08 (fully gated or free quota)
- [ ] Monthly, annual, and lifetime products are offered on the paywall
- [ ] Restore purchases works and re-grants entitlement
- [ ] Purchase + restore + gating verified via StoreKit Testing / sandbox
- [ ] Paywall is presented at the pre-delete summary moment

## Blocked by

- 04 — Batch delete + summary + Recently Deleted
- 08 — Identity & monetization decisions
