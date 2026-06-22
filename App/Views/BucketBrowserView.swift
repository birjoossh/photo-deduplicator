import SwiftUI

/// Home screen: shows either a thumbnail grid (default) or a bucket list,
/// toggled via a toolbar button. Replaces the old Month/Year-only list view.
struct BucketBrowserView: View {
    @EnvironmentObject private var libraryVM: LibraryViewModel
    @State private var showSettings = false
    @State private var showGrid = true        // Default: thumbnail grid (TASK-M1-008)

    var body: some View {
        NavigationStack {
            Group {
                if showGrid {
                    ThumbnailGridView()
                } else {
                    legacyBucketList
                }
            }
            .navigationTitle("Reclaim")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !showGrid {
                        // Legacy list still supports Month/Year only for backward compat
                        Picker("View", selection: legacyGranularityBinding) {
                            Text("Month").tag(PhotoBucket.Granularity.month)
                            Text("Year").tag(PhotoBucket.Granularity.year)
                        }
                        .pickerStyle(.segmented)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack {
                        Button {
                            showGrid.toggle()
                        } label: {
                            Image(systemName: showGrid ? "list.bullet" : "square.grid.3x3")
                        }
                        .accessibilityLabel(showGrid ? "Switch to list" : "Switch to grid")
                        Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .refreshable { await libraryVM.refresh() }
        }
    }

    // MARK: - Legacy bucket list (Month/Year list view)

    private var legacyBucketList: some View {
        Group {
            if libraryVM.isLoading && legacyBuckets.isEmpty {
                ProgressView("Loading your library…")
            } else if legacyBuckets.isEmpty {
                ContentUnavailableView(
                    "No photos found",
                    systemImage: "photo.on.rectangle.angled",
                    description: Text("There are no photos in your library to analyze yet.")
                )
            } else {
                List {
                    if libraryVM.authStatus == .limited {
                        Section {
                            LimitedAccessBanner()
                        }
                    }
                    Section {
                        ForEach(legacyBuckets) { bucket in
                            NavigationLink(value: bucket.id) {
                                BucketRow(bucket: bucket)
                            }
                        }
                    } footer: {
                        Text("Tap a period to scan for duplicates and junk. Scanning is always free.")
                    }
                }
                .navigationDestination(for: String.self) { bucketID in
                    if let bucket = legacyBuckets.first(where: { $0.id == bucketID }) {
                        ScanFlowView(bucket: bucket)
                    }
                }
            }
        }
    }

    /// For the legacy list, only show Month or Year granularity.
    private var legacyGranularity: PhotoBucket.Granularity {
        switch libraryVM.granularity {
        case .month, .day, .week: return .month
        case .year: return .year
        }
    }

    private var legacyBuckets: [PhotoBucket] {
        legacyGranularity == .month ? libraryVM.monthBuckets : libraryVM.yearBuckets
    }

    private var legacyGranularityBinding: Binding<PhotoBucket.Granularity> {
        Binding(
            get: { legacyGranularity },
            set: { libraryVM.setGranularity($0) }
        )
    }
}

struct BucketRow: View {
    let bucket: PhotoBucket
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(bucket.title).font(.headline)
                HStack(spacing: 6) {
                    Text("\(bucket.assetCount) photos").font(.subheadline).foregroundStyle(.secondary)
                    scanStatusBadge
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(ByteFormat.string(bucket.totalBytes))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                reclaimableLabel
            }
        }
        .padding(.vertical, 2)
    }

    /// Compact scan-status badge. Hidden for .notScanned to keep rows clean.
    @ViewBuilder
    private var scanStatusBadge: some View {
        switch bucket.scanStatus {
        case .notScanned:
            EmptyView()
        case .scanning:
            Label("Scanning", systemImage: "arrow.clockwise")
                .font(.caption2.bold())
                .foregroundStyle(.blue)
        case .scanned:
            Label("Scanned", systemImage: "checkmark.circle.fill")
                .font(.caption2)
                .foregroundStyle(.green)
        }
    }

    /// Shows estimated reclaimable space after scan, or "—" placeholder (TDS-204).
    @ViewBuilder
    private var reclaimableLabel: some View {
        if bucket.scanStatus == .scanned, let reclaimable = bucket.reclaimableBytes {
            Text("~\(ByteFormat.string(reclaimable)) reclaimable")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.orange)
        } else if bucket.scanStatus == .scanned {
            Text("~0 reclaimable")
                .font(.caption2)
                .foregroundStyle(.secondary)
        } else {
            Text("—")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }
}

struct LimitedAccessBanner: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Limited access", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.bold())
                .foregroundStyle(.orange)
            Text("Reclaim can only see some photos. Grant full access in Settings to find duplicates across your whole library.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.caption.bold())
        }
    }
}
