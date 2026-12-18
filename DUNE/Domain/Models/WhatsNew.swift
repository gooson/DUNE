import Foundation

enum WhatsNewArea: String, CaseIterable, Codable, Hashable, Sendable {
    case today
    case activity
    case wellness
    case life
    case watch
    case settings

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        self = WhatsNewArea(rawValue: rawValue) ?? .today
    }
}

struct WhatsNewMedia: Codable, Hashable, Sendable {
    let assetName: String
    let captionKey: String
    let altKey: String

    var caption: String { String(localized: String.LocalizationValue(captionKey)) }
    var altText: String { String(localized: String.LocalizationValue(altKey)) }
}

struct WhatsNewFeatureItem: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let titleKey: String
    let summaryKey: String
    let symbolName: String
    let area: WhatsNewArea
    let screenshotAsset: String?
    let pathKey: String?
    let media: [WhatsNewMedia]
    let isFeatured: Bool
    let isRecent: Bool
    let platformKey: String?
    let videoResource: String?
    let title: String
    let summary: String

    var platform: String? { platformKey.map { String(localized: String.LocalizationValue($0)) } }

    var path: String? {
        pathKey.map { String(localized: String.LocalizationValue($0)) }
    }

    enum CodingKeys: String, CodingKey {
        case id, titleKey, summaryKey, symbolName, area, screenshotAsset, pathKey, media
        case isFeatured, isRecent, platformKey, videoResource
    }

    init(
        id: String, titleKey: String, summaryKey: String, symbolName: String,
        area: WhatsNewArea, screenshotAsset: String? = nil, pathKey: String? = nil,
        media: [WhatsNewMedia] = [], isFeatured: Bool = false, isRecent: Bool = false,
        platformKey: String? = nil, videoResource: String? = nil
    ) {
        self.id = id
        self.titleKey = titleKey
        self.summaryKey = summaryKey
        self.symbolName = symbolName
        self.area = area
        self.screenshotAsset = screenshotAsset
        self.pathKey = pathKey
        self.media = media
        self.isFeatured = isFeatured
        self.isRecent = isRecent
        self.platformKey = platformKey
        self.videoResource = videoResource
        self.title = String(localized: String.LocalizationValue(titleKey))
        self.summary = String(localized: String.LocalizationValue(summaryKey))
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        titleKey = try container.decode(String.self, forKey: .titleKey)
        summaryKey = try container.decode(String.self, forKey: .summaryKey)
        symbolName = try container.decode(String.self, forKey: .symbolName)
        area = try container.decode(WhatsNewArea.self, forKey: .area)
        screenshotAsset = try container.decodeIfPresent(String.self, forKey: .screenshotAsset)
        pathKey = try container.decodeIfPresent(String.self, forKey: .pathKey)
        media = try container.decodeIfPresent([WhatsNewMedia].self, forKey: .media) ?? []
        isFeatured = try container.decodeIfPresent(Bool.self, forKey: .isFeatured) ?? false
        isRecent = try container.decodeIfPresent(Bool.self, forKey: .isRecent) ?? false
        platformKey = try container.decodeIfPresent(String.self, forKey: .platformKey)
        videoResource = try container.decodeIfPresent(String.self, forKey: .videoResource)
        title = String(localized: String.LocalizationValue(titleKey))
        summary = String(localized: String.LocalizationValue(summaryKey))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(titleKey, forKey: .titleKey)
        try container.encode(summaryKey, forKey: .summaryKey)
        try container.encode(symbolName, forKey: .symbolName)
        try container.encode(area, forKey: .area)
        try container.encodeIfPresent(screenshotAsset, forKey: .screenshotAsset)
        try container.encodeIfPresent(pathKey, forKey: .pathKey)
        if !media.isEmpty { try container.encode(media, forKey: .media) }
        if isFeatured { try container.encode(isFeatured, forKey: .isFeatured) }
        if isRecent { try container.encode(isRecent, forKey: .isRecent) }
        try container.encodeIfPresent(platformKey, forKey: .platformKey)
        try container.encodeIfPresent(videoResource, forKey: .videoResource)
    }
}

enum WhatsNewAnnouncementScope: String, Codable, Sendable {
    case all
    case recent
}

/// Metadata-only entry in catalog.json (no features).
struct WhatsNewReleaseIndex: Codable, Sendable {
    let version: String
    let introKey: String
    let announcementScope: WhatsNewAnnouncementScope?
}

/// Full release with features, assembled from catalog index + per-version JSON.
struct WhatsNewReleaseData: Codable, Identifiable, Hashable, Sendable {
    let version: String
    let introKey: String
    let features: [WhatsNewFeatureItem]
    let intro: String

    var id: String { version }

    enum CodingKeys: String, CodingKey {
        case version, introKey, features
    }

    init(version: String, introKey: String, features: [WhatsNewFeatureItem]) {
        self.version = version
        self.introKey = introKey
        self.features = features
        self.intro = String(localized: String.LocalizationValue(introKey))
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(String.self, forKey: .version)
        introKey = try container.decode(String.self, forKey: .introKey)
        features = try container.decode([WhatsNewFeatureItem].self, forKey: .features)
        intro = String(localized: String.LocalizationValue(introKey))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(introKey, forKey: .introKey)
        try container.encode(features, forKey: .features)
    }
}

/// Catalog index with release metadata and optional aliases for maintenance versions.
struct WhatsNewCatalogIndex: Codable, Sendable {
    let versionAliases: [String: String]?
    /// Older releases whose announcements are included in a later release's history entry.
    let historyConsolidations: [String: String]?
    let releases: [WhatsNewReleaseIndex]
}

/// Per-version detail file — contains version + features array.
struct WhatsNewVersionDetail: Codable, Sendable {
    let version: String
    let features: [WhatsNewFeatureItem]
}
