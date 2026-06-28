import SwiftUI

// MARK: - Fold state (TASK-M5-001, REQ-129, TDS-211, TDS-195)

/// Per-session fold state for bucket headers. Lives in the view layer only —
/// never reaches LibraryViewModel (TDS-211, TDS-195, TDS-196).
///
/// Using a value type (struct) makes the toggle logic directly unit-testable
/// without a SwiftUI view host (see FoldableBucketTests).
struct FoldState: Equatable {
    private(set) var collapsedIDs: Set<String> = []

    /// Toggles the collapsed state of the given bucket id.
    /// Does NOT interact with selection or aggregation (TDS-193, TDS-195).
    mutating func toggle(id: String) {
        if collapsedIDs.contains(id) {
            collapsedIDs.remove(id)
        } else {
            collapsedIDs.insert(id)
        }
    }

    /// Returns true when the bucket with the given id is currently collapsed.
    func isCollapsed(id: String) -> Bool {
        collapsedIDs.contains(id)
    }
}

/// Apple Photos–style lazy thumbnail grid home screen (TASK-M1-008, TASK-M1-009).
///
/// - Granularity tabs: Day / Week / Month / Year (REQ-120, REQ-121; TDS-192, TDS-193)
/// - Per-bucket section headers with select-all toggle (REQ-122; TDS-194)
/// - Per-asset selection with checkmark overlay (REQ-122; TDS-194)
/// - Bottom bar with selected count (TDS-195)
/// - Pinch-to-zoom steps through `PresentationConfig.gridZoomColumns` (REQ-123; TDS-196)
/// - Foldable bucket headers via chevron toggle (REQ-129; TDS-211)
///
/// Selection is ENTIRELY separate from analysis. Column count changes never affect
/// `selectedAssetIDs` (TDS-196). Fold state is ENTIRELY separate from selection —
/// collapsing a bucket never alters `selectedAssetIDs` (TDS-195).
struct ThumbnailGridView: View {
    @EnvironmentObject private var libraryVM: LibraryViewModel

    /// Current zoom level index into `PresentationConfig.gridZoomColumns`.
    @State private var zoomIndex: Int = PresentationConfig.defaultZoomIndex

    /// Accumulated magnification gesture scale (resets after each gesture ends).
    @State private var magnifyScale: CGFloat = 1.0

    /// Per-session fold state for time buckets (REQ-129, TDS-211).
    /// Survives granularity changes because it is @State on the persistent view instance.
    /// Never touches selectedAssetIDs (TDS-195).
    @State private var foldState: FoldState = FoldState()

    var body: some View {
        VStack(spacing: 0) {
            granularityPicker
                .padding(.horizontal)
                .padding(.vertical, 8)

            Divider()

            gridContent

            if libraryVM.selectedCount > 0 {
                selectionBar
            }
        }
        .gesture(magnificationGesture)
        .navigationTitle("Library")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if libraryVM.selectedCount > 0 {
                    Button("Clear") { libraryVM.clearSelection() }
                }
            }
        }
    }

    // MARK: - Granularity picker (REQ-120, TDS-192)

    private var granularityPicker: some View {
        Picker("Granularity", selection: granularityBinding) {
            Text("Day").tag(PhotoBucket.Granularity.day)
            Text("Week").tag(PhotoBucket.Granularity.week)
            Text("Month").tag(PhotoBucket.Granularity.month)
            Text("Year").tag(PhotoBucket.Granularity.year)
        }
        .pickerStyle(.segmented)
    }

    private var granularityBinding: Binding<PhotoBucket.Granularity> {
        Binding(
            get: { libraryVM.granularity },
            set: { libraryVM.setGranularity($0) }
        )
    }

    // MARK: - Grid content

    private var currentColumns: Int {
        PresentationConfig.gridZoomColumns[zoomIndex]
    }

    /// Minimum cell dimension in points — drives the adaptive grid width.
    private var cellSize: CGFloat {
        // Screen width divided by column count, minus small gap allowance.
        let screenWidth = UIScreen.main.bounds.width
        return max(40, (screenWidth - CGFloat(currentColumns + 1) * 2) / CGFloat(currentColumns))
    }

    @ViewBuilder
    private var gridContent: some View {
        if libraryVM.isLoading && libraryVM.buckets.isEmpty {
            ProgressView("Loading library…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if libraryVM.buckets.isEmpty {
            ContentUnavailableView(
                "No photos",
                systemImage: "photo.on.rectangle.angled",
                description: Text("There are no photos for this time period.")
            )
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, pinnedViews: .sectionHeaders) {
                    ForEach(libraryVM.buckets) { bucket in
                        Section(
                            header: BucketSectionHeader(
                                bucket: bucket,
                                isCollapsed: foldState.isCollapsed(id: bucket.id),
                                onToggleCollapse: { foldState.toggle(id: bucket.id) }
                            )
                        ) {
                            // Conditionally omit grid body when bucket is collapsed (TDS-211).
                            // selectedAssetIDs is NOT read or written here — fold is purely
                            // presentational (TDS-195).
                            if !foldState.isCollapsed(id: bucket.id) {
                                LazyVGrid(
                                    columns: Array(
                                        repeating: GridItem(.flexible(), spacing: 2),
                                        count: currentColumns
                                    ),
                                    spacing: 2
                                ) {
                                    ForEach(bucket.assetIDs, id: \.self) { assetID in
                                        ThumbnailCell(
                                            assetID: assetID,
                                            isSelected: libraryVM.selectedAssetIDs.contains(assetID),
                                            cellSize: cellSize
                                        )
                                        .onTapGesture { libraryVM.toggleAsset(assetID) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Selection bar (TDS-195)

    private var selectionBar: some View {
        HStack {
            Text("\(libraryVM.selectedCount) selected")
                .font(.subheadline.bold())
            Spacer()
            NavigationLink(destination: selectedScanDestination) {
                Label("Scan Selected", systemImage: "magnifyingglass")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(libraryVM.selectedCount == 0)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    @ViewBuilder
    private var selectedScanDestination: some View {
        // Build a synthetic bucket from current selection for the scan flow.
        let selectedIDs = Array(libraryVM.selectedAssetIDs)
        if !selectedIDs.isEmpty {
            // Find all assets matching selected IDs, form a temporary bucket
            let selectedAssets = libraryVM.buckets
                .flatMap { $0.assetIDs }
                .filter { libraryVM.selectedAssetIDs.contains($0) }

            if !selectedAssets.isEmpty {
                // Emit a temporary placeholder bucket for the scan flow
                let tempBucket = PhotoBucket(
                    id: "selection-\(UUID().uuidString)",
                    granularity: libraryVM.granularity,
                    title: "Selected (\(libraryVM.selectedCount))",
                    year: 0,
                    month: nil,
                    assetCount: libraryVM.selectedCount,
                    totalBytes: 0,
                    assetIDs: selectedAssets
                )
                ScanFlowView(bucket: tempBucket)
            } else {
                EmptyView()
            }
        } else {
            EmptyView()
        }
    }

    // MARK: - Pinch-to-zoom (TASK-M1-009, REQ-123, TDS-196)

    private var magnificationGesture: some Gesture {
        MagnificationGesture()
            .onChanged { scale in magnifyScale = scale }
            .onEnded { scale in
                // Pinch in (scale < 1) → fewer columns (larger cells, lower index)
                // Pinch out (scale > 1) → more columns (smaller cells, higher index)
                let threshold: CGFloat = 0.15
                if scale < (1.0 - threshold) {
                    // Fewer columns
                    zoomIndex = max(0, zoomIndex - 1)
                } else if scale > (1.0 + threshold) {
                    // More columns
                    zoomIndex = min(PresentationConfig.gridZoomColumns.count - 1, zoomIndex + 1)
                }
                magnifyScale = 1.0
                // NOTE: selectedAssetIDs is NOT touched here (TDS-196)
            }
    }
}

// MARK: - Bucket section header

private struct BucketSectionHeader: View {
    let bucket: PhotoBucket
    /// Whether the bucket body is currently collapsed (TDS-211, REQ-129).
    let isCollapsed: Bool
    /// Callback to toggle collapsed state. Pure view-layer — no VM call (TDS-195).
    let onToggleCollapse: () -> Void

    @EnvironmentObject private var libraryVM: LibraryViewModel

    private var allSelected: Bool {
        Set(bucket.assetIDs).isSubset(of: libraryVM.selectedAssetIDs)
    }

    var body: some View {
        HStack {
            // Chevron fold toggle (REQ-129, TDS-211).
            // Distinct from the select-all circle button — tap targets are separate.
            // This button calls onToggleCollapse only — it never touches selectedAssetIDs (TDS-195).
            Button(action: onToggleCollapse) {
                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.caption.bold())
                    .foregroundStyle(Color.secondary)
                    .frame(width: 20, height: 20)
            }
            .accessibilityLabel(isCollapsed ? "Expand bucket" : "Collapse bucket")

            Text(bucket.title)
                .font(.subheadline.bold())
            Text("(\(bucket.assetCount))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            // Select-all circle button — unchanged; calls LibraryViewModel.toggleBucket (TDS-194).
            Button {
                libraryVM.toggleBucket(bucket)
            } label: {
                Image(systemName: allSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(allSelected ? Color.accentColor : Color.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(.regularMaterial)
    }
}

// MARK: - Thumbnail cell with selection overlay

private struct ThumbnailCell: View {
    let assetID: String
    let isSelected: Bool
    let cellSize: CGFloat

    var body: some View {
        ZStack(alignment: .topTrailing) {
            AssetThumbnailView(assetID: assetID, maxDimension: PresentationConfig.thumbnailTargetPx)
                .frame(width: cellSize, height: cellSize)
                .clipped()

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.white, .tint)
                    .padding(4)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 0)
                .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 3)
        )
        .contentShape(Rectangle())
    }
}
