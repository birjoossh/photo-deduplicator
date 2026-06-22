import Foundation

// MARK: - Observability contract (TDS-021, TDS-125–TDS-145, TASK-M3-005)

/// The 13 required product and quality events (TDS-125–TDS-136).
///
/// Privacy invariant (ADR-M3-002): all associated values MUST be typed enums,
/// `Int`, or `Double` scalar buckets. Raw `String` parameters that could carry
/// `PHAsset` filenames, local identifiers, or any user-identifiable content are
/// prohibited by this type contract. (TDS-143, TDS-144, TDS-145)
enum ObservabilityEvent: Sendable, Equatable {
    case scanStarted                             // TDS-125
    case scanCompleted                           // TDS-126
    case scanFailed                              // TDS-127
    case groupCountProduced(Int)                 // TDS-128
    case junkCountProduced(Int)                  // TDS-129
    case reviewOverridePerformed                 // TDS-130
    case deleteSummaryShown                      // TDS-131
    case paywallShown                            // TDS-132
    case purchaseCompleted                       // TDS-133
    case deleteConfirmed(assetCount: Int)        // TDS-134
    case deleteCanceled                          // TDS-135
    case deleteFailed                            // TDS-136
}

/// The 6 required analytics dimensions (TDS-137–TDS-142).
///
/// All dimension values are typed enums or bucketed scalars — never raw strings
/// sourced from `PHAsset` metadata. (TDS-143–TDS-145, ADR-M3-002)
enum ObservabilityDimension: Sendable, Equatable {
    case entrySource(EntrySource)                                              // TDS-137
    case assetScopeSize(ScopeSizeBucket)                                      // TDS-138
    case bucketType(BucketType)                                                // TDS-139
    case scanDurationBucket(ScanDurationBucket)                               // TDS-140
    case entitlementState(EntitlementState)                                    // TDS-141
    /// App version and threshold config version combined. Both are developer-set
    /// strings (not user data) — safe to include. (TDS-142)
    case versionContext(appVersion: String, thresholdConfigVersion: String)   // TDS-142

    /// How the user entered this session (TDS-137).
    enum EntrySource: Sendable, Equatable {
        case fullLibrary
        case shareExtension
    }

    /// Bucketed asset count so scope size is not an exact fingerprint (TDS-138).
    enum ScopeSizeBucket: Sendable, Equatable {
        case under100
        case under500
        case under1000
        case over1000

        static func from(_ count: Int) -> ScopeSizeBucket {
            switch count {
            case ..<100:  return .under100
            case ..<500:  return .under500
            case ..<1000: return .under1000
            default:      return .over1000
            }
        }
    }

    /// Time granularity of the scanned bucket (TDS-139).
    enum BucketType: Sendable, Equatable {
        case day
        case week
        case month
        case year
        case shareExtension
    }

    /// Wall-clock scan duration, bucketed to avoid exact timing fingerprints (TDS-140).
    enum ScanDurationBucket: Sendable, Equatable {
        case under1s
        case under5s
        case under15s
        case over15s

        static func from(_ seconds: TimeInterval) -> ScanDurationBucket {
            switch seconds {
            case ..<1:   return .under1s
            case ..<5:   return .under5s
            case ..<15:  return .under15s
            default:     return .over15s
            }
        }
    }

    /// Entitlement state at the time of the event (TDS-141).
    enum EntitlementState: Sendable, Equatable {
        case free
        case paid
        case trial
    }
}

// MARK: - Protocol

/// Injectable observability boundary.
///
/// Tests inject an `ObservabilitySpy`. Production uses `ObservabilityLogger` (no-op
/// for v1 until an analytics vendor is selected). The protocol is the stable contract;
/// the production sink body can be replaced at any time without changing call sites.
/// (ADR-M3-002, TDS-182)
protocol ObservabilityLogging: Sendable {
    func log(event: ObservabilityEvent, dimensions: [ObservabilityDimension])
}

// MARK: - Production no-op

/// Production sink — no-op for v1 (no analytics vendor selected at App Store
/// submission time). Replace the body when a vendor is integrated (post-v1).
/// Does NOT transmit any data. (TDS-143, TDS-183, ADR-M3-002)
struct ObservabilityLogger: ObservabilityLogging, Sendable {
    func log(event: ObservabilityEvent, dimensions: [ObservabilityDimension]) {
        // No-op for v1. Swap this body when an analytics vendor is integrated.
        // All 13 event types and 6 dimension types are modeled above so the
        // schema is stable and call sites do not change when the sink is wired.
    }
}
