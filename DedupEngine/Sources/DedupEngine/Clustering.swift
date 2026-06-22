import Foundation

/// The minimal fingerprint the clusterer needs for one asset. The iOS layer
/// builds these from `PHAsset` + a computed `PerceptualHash`.
public struct AssetFingerprint: Sendable, Equatable {
    public let id: String
    public let hash: PerceptualHash
    public let creationDate: Date
    /// Photos taken in a single burst share this identifier; treated as dups.
    public let burstID: String?

    public init(id: String, hash: PerceptualHash, creationDate: Date, burstID: String? = nil) {
        self.id = id
        self.hash = hash
        self.creationDate = creationDate
        self.burstID = burstID
    }
}

/// Stage-1 coarse clustering: groups assets that are perceptually similar.
///
/// Two assets join the same group when they are within `hammingThreshold` bits
/// AND taken within `timeWindow` of each other, OR when they share a burst id.
/// Sorting by time + a sliding window keeps this near-linear instead of O(n^2)
/// on large libraries.
public enum DuplicateClusterer {
    public static func cluster(
        _ items: [AssetFingerprint],
        hammingThreshold: Int = Thresholds.hammingThreshold,
        timeWindow: TimeInterval = Thresholds.timeWindow
    ) -> [[String]] {
        guard items.count > 1 else { return [] }

        let sorted = items.sorted { $0.creationDate < $1.creationDate }
        var uf = UnionFind(count: sorted.count)

        for i in 0..<sorted.count {
            var j = i + 1
            while j < sorted.count {
                let dt = sorted[j].creationDate.timeIntervalSince(sorted[i].creationDate)
                let sameBurst = burstMatch(sorted[i].burstID, sorted[j].burstID)
                // Outside the time window and not a burst: no later item can match i either.
                if dt > timeWindow && !sameBurst { break }

                if sameBurst || sorted[i].hash.hammingDistance(to: sorted[j].hash) <= hammingThreshold {
                    uf.union(i, j)
                }
                j += 1
            }
        }

        // Collect members per representative root, preserving time order.
        var groups: [Int: [String]] = [:]
        for idx in 0..<sorted.count {
            groups[uf.find(idx), default: []].append(sorted[idx].id)
        }
        return groups.values.filter { $0.count > 1 }.map { $0 }
    }

    private static func burstMatch(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b else { return false }
        return a == b
    }
}

/// Classic union-find with path compression + union by rank.
struct UnionFind {
    private var parent: [Int]
    private var rank: [Int]

    init(count: Int) {
        parent = Array(0..<count)
        rank = [Int](repeating: 0, count: count)
    }

    mutating func find(_ x: Int) -> Int {
        var root = x
        while parent[root] != root { root = parent[root] }
        var cur = x
        while parent[cur] != root {
            let next = parent[cur]
            parent[cur] = root
            cur = next
        }
        return root
    }

    mutating func union(_ a: Int, _ b: Int) {
        let ra = find(a), rb = find(b)
        guard ra != rb else { return }
        if rank[ra] < rank[rb] {
            parent[ra] = rb
        } else if rank[ra] > rank[rb] {
            parent[rb] = ra
        } else {
            parent[rb] = ra
            rank[ra] += 1
        }
    }
}
