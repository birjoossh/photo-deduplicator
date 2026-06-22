# 08 — Identity & monetization decisions

**Type:** HITL

## What to build

A human decision slice that unblocks store-facing work. No production code — the
output is a set of confirmed decisions plus configured App Store Connect products.

Decisions to make:
- App name / branding.
- Bundle identifier prefix and App Group identifier (replacing `com.example.*`).
- Subscription price points (monthly, annual) and lifetime unlock price.
- Free trial length.
- **Free-tier delete policy:** fully gate bulk deletion behind purchase, vs.
  allow a small free quota (e.g. N free deletes) to build trust before the paywall.

Then create the corresponding products in App Store Connect (monthly sub, annual
sub, lifetime non-consumable).

## Acceptance criteria

- [ ] App name, bundle ID prefix, and App Group ID are decided and recorded
- [ ] Price points and trial length are decided and recorded
- [ ] Free-tier delete policy is decided and recorded
- [ ] App Store Connect products are created (monthly, annual, lifetime)
- [ ] Decisions are reflected back into `prd.md` (§7, §11) and `tds.md` (§13)

## Blocked by

None - can start immediately.
