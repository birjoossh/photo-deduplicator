import SwiftUI

/// Loads and displays a single asset's thumbnail from the photo library, async.
struct AssetThumbnailView: View {
    let assetID: String
    var maxDimension: Int = 200

    @EnvironmentObject private var libraryVM: LibraryViewModel
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .clipped()
        .task(id: assetID) {
            if let cg = await libraryVM.library.loadDisplayThumbnail(for: assetID, maxDimension: maxDimension) {
                image = UIImage(cgImage: cg)
            }
        }
    }
}
