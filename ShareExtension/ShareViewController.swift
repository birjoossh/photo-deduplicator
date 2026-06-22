import UIKit
import Photos
import UniformTypeIdentifiers

/// Lightweight share extension (issues 10 + 11). It does NO heavy analysis
/// (respecting the ~120 MB extension memory ceiling) — it only resolves the
/// shared items to PhotoKit local identifiers, writes them to the App Group, and
/// opens the main app via the `reclaim://share` URL scheme for the real work.
final class ShareViewController: UIViewController {
    private let selectionKey = "reclaim.sharedSelection"
    private let appGroupID = "group.com.brijgupta.reclaim"
    private let urlScheme = "reclaim"

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let label = UILabel()
        label.text = "Opening in Reclaim…"
        label.textColor = .secondaryLabel
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        Task { await process() }
    }

    private func process() async {
        let filenames = await collectFilenames()
        let identifiers = resolveLocalIdentifiers(forFilenames: filenames)
        writeSelection(identifiers)
        openMainApp()
        extensionContext?.completeRequest(returningItems: nil)
    }

    /// Loads each attachment as a file representation and records its filename —
    /// the reliable signal the Photos share sheet exposes (see issue 10 findings).
    private func collectFilenames() async -> [String] {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else { return [] }
        var names: [String] = []
        for item in items {
            for provider in item.attachments ?? [] {
                guard provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
                    || provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) else { continue }
                let type = provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier)
                    ? UTType.movie.identifier : UTType.image.identifier
                if let name = await loadFilename(provider: provider, type: type) {
                    names.append(name)
                }
            }
        }
        return names
    }

    private func loadFilename(provider: NSItemProvider, type: String) async -> String? {
        await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            provider.loadFileRepresentation(forTypeIdentifier: type) { url, _ in
                continuation.resume(returning: url?.lastPathComponent)
            }
        }
    }

    /// Fallback resolution (issue 10): map filenames back to PHAsset local
    /// identifiers via `PHAssetResource.originalFilename`. Metadata-only, so it
    /// stays well within the extension memory ceiling.
    private func resolveLocalIdentifiers(forFilenames filenames: [String]) -> [String] {
        guard !filenames.isEmpty,
              PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized
        else { return [] }

        let wanted = Set(filenames.map { $0.lowercased() })
        var matches: [String] = []
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "mediaType == %d || mediaType == %d",
            PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue
        )
        let result = PHAsset.fetchAssets(with: options)
        result.enumerateObjects { asset, _, stop in
            let name = PHAssetResource.assetResources(for: asset).first?.originalFilename.lowercased()
            if let name, wanted.contains(name) {
                matches.append(asset.localIdentifier)
                if matches.count == wanted.count { stop.pointee = true }
            }
        }
        return matches
    }

    /// Mirrors `AppGroupBridge.SharedSelection` so the default `JSONEncoder` /
    /// `JSONDecoder` round-trip matches the app side exactly.
    private struct Payload: Codable {
        var assetIdentifiers: [String]
        var createdAt: Date
    }

    private func writeSelection(_ identifiers: [String]) {
        guard let defaults = UserDefaults(suiteName: appGroupID) else { return }
        let payload = Payload(assetIdentifiers: identifiers, createdAt: Date())
        if let data = try? JSONEncoder().encode(payload) {
            defaults.set(data, forKey: selectionKey)
        }
    }

    private func openMainApp() {
        guard let url = URL(string: "\(urlScheme)://share") else { return }
        var responder: UIResponder? = self
        while let r = responder {
            if let app = r as? UIApplication {
                app.open(url, options: [:], completionHandler: nil)
                return
            }
            responder = r.next
        }
    }
}
