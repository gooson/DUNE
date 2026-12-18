import Foundation
import OSLog

/// Shared release catalog for the What's New surface.
/// Loads from per-version JSON files bundled individually from `whats-new/`.
final class WhatsNewManager: Sendable {
    static let shared = WhatsNewManager()

    private let releases: [WhatsNewReleaseData]
    private let versionAliases: [String: String]
    private let historyConsolidations: [String: String]
    private let announcementScopes: [String: WhatsNewAnnouncementScope]

    init(bundle: Bundle = .main) {
        guard let catalogURL = bundle.url(forResource: "catalog", withExtension: "json") else {
            AppLogger.data.error("[WhatsNew] catalog.json not found in bundle")
            releases = []
            versionAliases = [:]
            historyConsolidations = [:]
            announcementScopes = [:]
            return
        }

        let decoder = JSONDecoder()
        let catalogIndex: WhatsNewCatalogIndex
        do {
            let data = try Data(contentsOf: catalogURL)
            catalogIndex = try decoder.decode(WhatsNewCatalogIndex.self, from: data)
        } catch {
            AppLogger.data.error("[WhatsNew] Failed to decode catalog.json: \(error)")
            releases = []
            versionAliases = [:]
            historyConsolidations = [:]
            announcementScopes = [:]
            return
        }

        var loaded: [WhatsNewReleaseData] = []
        for entry in catalogIndex.releases {
            guard let versionURL = bundle.url(
                forResource: entry.version,
                withExtension: "json"
            ) else {
                AppLogger.data.warning("[WhatsNew] \(entry.version).json not found, skipping")
                continue
            }

            do {
                let data = try Data(contentsOf: versionURL)
                let detail = try decoder.decode(WhatsNewVersionDetail.self, from: data)
                let release = WhatsNewReleaseData(
                    version: entry.version,
                    introKey: entry.introKey,
                    features: detail.features
                )
                loaded.append(release)
            } catch {
                AppLogger.data.error("[WhatsNew] Failed to decode \(entry.version).json: \(error)")
            }
        }

        releases = loaded
        versionAliases = catalogIndex.versionAliases ?? [:]
        historyConsolidations = catalogIndex.historyConsolidations ?? [:]
        announcementScopes = Dictionary(catalogIndex.releases.compactMap { entry in
            entry.announcementScope.map { (entry.version, $0) }
        }, uniquingKeysWith: { first, _ in first })
    }

    /// Test-only initializer with pre-built releases.
    init(
        releases: [WhatsNewReleaseData],
        versionAliases: [String: String] = [:],
        historyConsolidations: [String: String] = [:],
        announcementScopes: [String: WhatsNewAnnouncementScope] = [:]
    ) {
        self.releases = releases
        self.versionAliases = versionAliases
        self.historyConsolidations = historyConsolidations
        self.announcementScopes = announcementScopes
    }

    func currentAppVersion(bundle: Bundle = .main) -> String {
        bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    func currentBuildNumber(bundle: Bundle = .main) -> String {
        bundle.infoDictionary?["CFBundleVersion"] as? String ?? ""
    }

    var latestRelease: WhatsNewReleaseData? { releases.first }

    private func expandedVersion(_ version: String) -> String {
        let components = version.split(separator: ".", omittingEmptySubsequences: false)
        guard components.count == 2,
              components.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }) else {
            return version
        }
        return "\(version).0"
    }

    func currentRelease(for version: String) -> WhatsNewReleaseData? {
        releases.first { $0.version == version }
            ?? releases.first { expandedVersion($0.version) == expandedVersion(version) }
            ?? versionAliases[version].flatMap { alias in releases.first { $0.version == alias } }
    }

    /// Features announced for this version, without changing the full release used by existing callers.
    func announcement(for release: WhatsNewReleaseData) -> WhatsNewReleaseData {
        let scoped = scopedFeatures(in: release)
        guard let targetIndex = releases.firstIndex(where: { $0.version == release.version }) else {
            return WhatsNewReleaseData(version: release.version, introKey: release.introKey, features: scoped)
        }
        let sources = releases.dropFirst(targetIndex + 1).filter {
            historyConsolidations[$0.version] == release.version
        }
        let latestByID = Dictionary(release.features.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var features = scoped
        var seen = Set(features.map(\.id))
        for source in sources {
            for feature in scopedFeatures(in: source) where seen.insert(feature.id).inserted {
                features.append(latestByID[feature.id] ?? feature)
            }
        }
        return WhatsNewReleaseData(version: release.version, introKey: release.introKey, features: features)
    }

    /// Earlier visible announcements in catalog order (newest first).
    func previousAnnouncements(before release: WhatsNewReleaseData) -> [WhatsNewReleaseData] {
        guard let currentIndex = releases.firstIndex(where: { $0.version == release.version }) else { return [] }
        let visible = releases[currentIndex...]
        let visibleVersions = Set(visible.map(\.version))
        return releases.enumerated().dropFirst(currentIndex + 1).filter { pair in
            let (sourceIndex, candidate) = pair
            guard let target = historyConsolidations[candidate.version],
                  visibleVersions.contains(target),
                  let targetIndex = releases.firstIndex(where: { $0.version == target }) else {
                return true
            }
            return targetIndex >= sourceIndex
        }.map { announcement(for: $0.element) }
    }

    /// Maintenance versions that resolve to this release.
    func aliases(for release: WhatsNewReleaseData) -> [String] {
        versionAliases.keys.filter { versionAliases[$0] == release.version }.sorted()
    }

    private func scopedFeatures(in release: WhatsNewReleaseData) -> [WhatsNewFeatureItem] {
        switch announcementScopes[release.version] {
        case .all: return release.features
        case .recent: return release.features.filter(\.isRecent)
        case nil: break
        }
        // Compatibility with catalogs created before announcementScope.
        guard release.version != releases.last?.version else { return release.features }
        let flagged = release.features.filter { $0.isRecent || $0.isFeatured }
        return flagged.isEmpty ? release.features : flagged
    }
}
