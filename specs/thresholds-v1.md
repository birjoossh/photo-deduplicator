# Threshold Config Spec — v1

**Status:** Draft · **Version:** thresholds-v1

---

## Purpose

This file defines the expected shape and governance rules for similarity and ranking thresholds used by Photo Dedup. It is a spec artifact, not runtime code, and should be implemented in app code as a versioned config surface.

## Config Areas

### 1. Candidate generation
- Time-window threshold for likely related captures.
- Burst-neighborhood threshold.
- Lightweight fingerprint prefilter threshold.
- Maximum candidate-pair fanout per asset.

### 2. Similarity scoring
- Exact-duplicate threshold.
- Near-duplicate threshold.
- Weak-pair rejection threshold.
- Cluster-link threshold for group formation.

### 3. Ranking
- Minimum winner margin for confident keep recommendation.
- Neutral fallback threshold when top candidates are too close.
- Per-signal weights, for example sharpness, resolution, exposure quality, edit penalty / bonus, and video-specific signals.

### 4. Junk rules
- Large-video cutoff.
- Screenshot confidence threshold.
- Future placeholders for blur and document-like classification.

### 5. Presentation (REQ-120–123 / TDS-192–196)
- Grid zoom levels (thumbnails-per-row) and default density.
- Thumbnail target pixel size for the browser grid.
- Supported time-bucket granularities (Day, Week, Month, Year) and default granularity.
- Presentation values are UI-only and must never change selection or analysis output.

### 6. Progressive streaming (REQ-125 / TDS-198–200)
- Whether progressive (incremental) results are enabled.
- Whether to emit on each finalized cluster.
- Minimum emit interval to avoid UI thrash.
- Ingest sub-batch size used to bound memory and pace emission.

## Governance Rules

- Every threshold set must have a version string.
- Threshold changes must be reviewed as behavior changes.
- Runtime code must not hardcode unexplained magic numbers outside the config surface.
- UI confidence labels must map directly to threshold ranges.
- A threshold revision should include updated regression fixtures where relevant.

## Suggested Runtime Shape

```json
{
  "version": "thresholds-v1",
  "candidate_generation": {
    "time_window_seconds": 0,
    "burst_neighbor_distance": 0,
    "prefilter_similarity_min": 0.0,
    "max_candidate_pairs_per_asset": 0
  },
  "similarity": {
    "exact_duplicate_min": 0.0,
    "near_duplicate_min": 0.0,
    "weak_pair_reject_below": 0.0,
    "cluster_link_min": 0.0
  },
  "ranking": {
    "confident_winner_margin": 0.0,
    "neutral_if_margin_below": 0.0,
    "weights": {
      "sharpness": 0.0,
      "resolution": 0.0,
      "exposure_quality": 0.0,
      "edit_recency": 0.0
    }
  },
  "junk": {
    "large_video_bytes_min": 0,
    "screenshot_confidence_min": 0.0
  },
  "presentation": {
    "grid_zoom_columns": [2, 3, 4, 5, 7],
    "default_zoom_columns": 4,
    "thumbnail_target_px": 256,
    "bucket_granularities": ["day", "week", "month", "year"],
    "default_bucket_granularity": "month"
  },
  "streaming": {
    "progressive_results_enabled": true,
    "emit_on_cluster_finalized": true,
    "min_emit_interval_ms": 150,
    "ingest_sub_batch_size": 200
  }
}
```

## Open Decisions

- Whether exact-duplicate and near-duplicate thresholds are device-class dependent.
- Whether ranking weights should be globally fixed or media-type specific.
- Whether to expose an alternate high-accuracy threshold set in v1.1.
