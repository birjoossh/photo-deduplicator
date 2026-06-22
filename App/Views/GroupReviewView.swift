import SwiftUI

/// The review grid: best-shot badges, per-photo toggles, live running totals,
/// and the path to the delete summary (issues 03 + 04 + 06).
struct GroupReviewView: View {
    @ObservedObject var reviewVM: ReviewViewModel
    @State private var showSummary = false

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 8)]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24, pinnedViews: []) {
                ForEach(reviewVM.categoriesPresent, id: \.self) { category in
                    categorySection(category)
                }
            }
            .padding()
            .padding(.bottom, 96)
        }
        .safeAreaInset(edge: .bottom) { runningTotalBar }
        .navigationDestination(isPresented: $showSummary) {
            DeleteSummaryView(reviewVM: reviewVM)
        }
    }

    @ViewBuilder
    private func categorySection(_ category: ReviewCategory) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(category.title, systemImage: category.systemImage)
                .font(.title3.bold())
            ForEach(reviewVM.groups(in: category)) { group in
                GroupCard(group: group, reviewVM: reviewVM, columns: columns)
            }
        }
    }

    private var runningTotalBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(reviewVM.totalMarkedCount) selected")
                    .font(.headline)
                Text("Frees ~\(ByteFormat.string(reviewVM.totalReclaimableBytes))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                showSummary = true
            } label: {
                Text("Review").bold().padding(.horizontal, 8)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(reviewVM.totalMarkedCount == 0)
        }
        .padding()
        .background(.bar)
    }
}

private struct GroupCard: View {
    let group: ReviewGroup
    @ObservedObject var reviewVM: ReviewViewModel
    let columns: [GridItem]

    var isExpanded: Bool {
        reviewVM.isExpanded[group.id, default: true]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Group header with expand/collapse for large groups (TASK-M2-007).
            groupHeader
            // Expanded: show photo grid.
            if isExpanded {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(group.members) { asset in
                        PhotoCell(asset: asset, group: group, reviewVM: reviewVM)
                    }
                }
            }
        }
        .padding(12)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var groupHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("\(group.members.count) item\(group.members.count == 1 ? "" : "s")")
                        .font(.subheadline).foregroundStyle(.secondary)

                    // Confidence label from KeepRecommendation (TASK-M2-005).
                    if let rec = group.keepRecommendation, group.category.suggestsKeep {
                        Text(rec.confidenceBucket.label)
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(confidenceBucketColor(rec.confidenceBucket).opacity(0.2),
                                        in: Capsule())
                            .foregroundStyle(confidenceBucketColor(rec.confidenceBucket))
                    }
                }

                // Group-level explanation tags (TASK-M2-005, TDS-039).
                if !group.groupTags.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(group.groupTags, id: \.rawValue) { tag in
                            Text(tag.keepLabel)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Spacer()

            // Selected count.
            Text("\(reviewVM.markedCount(in: group)) selected")
                .font(.subheadline).foregroundStyle(.secondary)

            // "Keep All" button for duplicate groups (TASK-M2-007, REQ-109).
            if group.category.suggestsKeep {
                Button {
                    reviewVM.keepAll(in: group)
                } label: {
                    Text("Keep All")
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            // Expand/collapse toggle for large groups (TASK-M2-007, REQ-108).
            if group.isLargeGroup {
                Button {
                    reviewVM.toggleExpansion(of: group.id)
                } label: {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private func confidenceBucketColor(_ bucket: ConfidenceBucket) -> Color {
        switch bucket {
        case .high:    return .green
        case .medium:  return .blue
        case .low:     return .orange
        case .neutral: return .gray
        }
    }
}

private struct PhotoCell: View {
    let asset: AssetSummary
    let group: ReviewGroup
    @ObservedObject var reviewVM: ReviewViewModel

    var body: some View {
        let marked = reviewVM.isMarked(asset.id)
        let isKeep = reviewVM.isSuggestedKeep(asset.id, in: group)
        let isKept = reviewVM.isKept(asset.id)

        AssetThumbnailView(assetID: asset.id)
            .aspectRatio(1, contentMode: .fill)
            .frame(minHeight: 96)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    // Keep star badge.
                    if isKeep {
                        Label("Keep", systemImage: "star.fill")
                            .labelStyle(.iconOnly)
                            .font(.caption2)
                            .padding(5)
                            .background(.yellow, in: Circle())
                            .padding(4)
                    }

                    // Explanation tag under the keep badge (TASK-M2-005, TDS-044).
                    if isKeep, let rec = group.keepRecommendation,
                       let tag = rec.explanationTags.first {
                        Text(tag.keepLabel)
                            .font(.system(size: 8).bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.6), in: Capsule())
                            .padding(.horizontal, 4)
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: marked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(marked ? Color.red : Color.white)
                    .shadow(radius: 1)
                    .padding(4)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(marked ? Color.red : Color.clear, lineWidth: 3)
            }
            .overlay(alignment: .bottomLeading) {
                // "Keep this" affordance on non-kept duplicate group members (TASK-M2-009).
                if group.category.suggestsKeep && !isKept == false {
                    // isKept == false means marked for deletion
                    EmptyView()
                } else if group.category.suggestsKeep && marked {
                    Button {
                        reviewVM.setKeep(asset.id, in: group)
                    } label: {
                        Text("Keep this")
                            .font(.system(size: 9).bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .background(.blue.opacity(0.85), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(4)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if group.category == .largeVideos {
                    Text(ByteFormat.string(asset.byteSize))
                        .font(.caption2.bold())
                        .padding(3)
                        .background(.black.opacity(0.6), in: Capsule())
                        .foregroundStyle(.white)
                        .padding(4)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { reviewVM.toggle(asset.id, in: group) }
            .opacity(marked ? 0.6 : 1)
    }
}
