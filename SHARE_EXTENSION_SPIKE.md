# Share Extension Feasibility Spike — Findings (Issue 10)

**Status:** Decision recorded · **Date:** 2026-06-21 · **Type:** HITL

## Question
Does the Photos share sheet reliably hand a third-party Share Extension
**deletable `PHAsset` local identifiers**? PhotoKit deletion
(`PHAssetChangeRequest.deleteAssets`) requires real `PHAsset`s — this is the top
integration risk in the TDS.

## What was built
A minimal Action/Share Extension target (`ShareExtension/`) sharing the App Group
`group.com.brijgupta.reclaim`, with an activation rule
(`NSExtensionActivationSupportsImageWithMaxCount` = 300,
`...MovieWithMaxCount` = 50) so it surfaces on multi-select in the Photos share
sheet. It is registered as principal class `ShareViewController`.

## Finding
**Selected items are delivered as `NSItemProvider` attachments carrying image/movie
*data* or a *file URL* — NOT a guaranteed `PHAsset.localIdentifier`.** There is no
public API that returns the originating asset's local identifier directly from the
share payload. (This matches Apple's documented `NSItemProvider` model; the share
sheet intentionally abstracts the source so extensions also work with non-Photos
sources like Files, Messages, etc.)

So a **direct** resolution to a deletable identifier is **not** reliably available.

## Decision: **CONDITIONAL GO**
Ship the share-sheet entry point with a **filename-metadata fallback**:

1. The extension loads each attachment's file representation and reads its
   filename (`url.lastPathComponent`).
2. It maps those filenames back to library assets via
   `PHAssetResource.originalFilename` (a **metadata-only** `PHAsset` fetch — no
   image decode, no ML — so it stays well within the ~120 MB extension ceiling).
3. The resolved `PHAsset.localIdentifier`s are written to the App Group and the
   main app is opened via `reclaim://share` to run the real analysis + deletion.

Implemented in `ShareExtension/ShareViewController.swift`
(`resolveLocalIdentifiers(forFilenames:)`).

### Conditions / known limitations
- Requires **full photo-library access** (the app requires this anyway).
- **Duplicate filenames** across the library are an inherent ambiguity; resolution
  takes the first match. Acceptable because the user always reviews before delete.
- Items shared from **non-Photos sources** (Files, screenshots saved elsewhere)
  may not match a library asset → they are silently skipped.
- If zero identifiers resolve, the main app simply lands on its normal in-app
  bucket flow (graceful fallback, no dead end).

### Why not "no-go"
The in-app flow is fully functional without the extension, but the share-sheet
entry is a meaningful convenience differentiator (PRD §4.4). The fallback makes it
reliable enough to ship, with the in-app path as the guaranteed backstop.

## Device verification (manual, required before release)
Simulators have no real Photos library, so the resolve path must be confirmed on
a physical device: multi-select in Photos → Share → Reclaim → confirm the handed
identifiers resolve and the scoped scan + delete works end-to-end.
