import Foundation
import Vision
import CoreGraphics

/// Production `FeaturePrinting` using Vision feature prints
/// (`VNGenerateImageFeaturePrintRequest` + `computeDistance`). Stage-2 only:
/// the engine calls this within Stage-1 clusters, so Vision cost is bounded to
/// candidates, not the whole library (TDS §4, issue 07).
///
/// Each asset's print is computed at most once per scan (in-memory cache), which
/// is what bounds the pairwise comparison cost. Prints can be seeded from /
/// exported as `Data` so the SwiftData cache (issue 05) can persist them across
/// scans.
final class VisionFeaturePrinter: FeaturePrinting, @unchecked Sendable {
    private let loadImage: @Sendable (String) async -> CGImage?
    private let lock = NSLock()
    private var prints: [String: VNFeaturePrintObservation] = [:]

    init(
        loadImage: @escaping @Sendable (String) async -> CGImage?,
        seed: [String: Data] = [:]
    ) {
        self.loadImage = loadImage
        for (id, data) in seed {
            if let obs = Self.decode(data) { prints[id] = obs }
        }
    }

    func featureDistance(_ a: String, _ b: String) async -> Float? {
        guard let pa = await print(for: a), let pb = await print(for: b) else { return nil }
        var distance = Float(0)
        do {
            try pa.computeDistance(&distance, to: pb)
            return distance
        } catch {
            return nil
        }
    }

    /// Exports all computed prints as archived `Data` for persistence.
    func exportedPrints() -> [String: Data] {
        lock.lock(); defer { lock.unlock() }
        return prints.compactMapValues { Self.encode($0) }
    }

    private func print(for id: String) async -> VNFeaturePrintObservation? {
        if let cached = lock.withLock({ prints[id] }) { return cached }

        guard let cg = await loadImage(id) else { return nil }
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do {
            try handler.perform([request])
            guard let obs = request.results?.first as? VNFeaturePrintObservation else { return nil }
            lock.withLock { prints[id] = obs }
            return obs
        } catch {
            return nil
        }
    }

    private static func encode(_ obs: VNFeaturePrintObservation) -> Data? {
        try? NSKeyedArchiver.archivedData(withRootObject: obs, requiringSecureCoding: true)
    }

    private static func decode(_ data: Data) -> VNFeaturePrintObservation? {
        try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: data)
    }
}
