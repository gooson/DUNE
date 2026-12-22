import Foundation

/// One participating account per installation. A new account or schema starts with no consent.
/// No raw Game Center ID, nickname, workout history or pending submission goes to disk.
@MainActor
final class CompetitionParticipationStore: CompetitionParticipationStoring {
    private struct Saved: Codable {
        let revision: String
        let participation: CompetitionParticipation
    }

    private static let key = "competition.participationRevision.v1"
    private static let connectionKey = "competition.connectedAccount.v1"
    private let directory: URL?
    private let defaults: UserDefaults
    private(set) var state: CompetitionParticipation?
    private var sessionAccount: String?

    // Connecting for rankings is independent of consenting to score publication.
    var rememberedAccount: String? {
        get { sessionAccount }
        set {
            sessionAccount = newValue
            if directory != nil { defaults.set(newValue, forKey: Self.connectionKey) }
        }
    }

    init(directory: URL? = nil, defaults: UserDefaults = .standard) {
        self.directory = directory
        self.defaults = defaults
        sessionAccount = directory == nil ? nil : defaults.string(forKey: Self.connectionKey)
        if let url, let revision = defaults.string(forKey: Self.key),
           let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode(Saved.self, from: data),
           saved.revision == revision {
            state = saved.participation
        }
    }

    private var url: URL? { directory?.appendingPathComponent("participation-v1.json") }

    func save(_ value: CompetitionParticipation?) throws {
        guard var directory, let url else {
            state = value
            return
        }
        // Invalidate permission before touching the protected file. Even if deletion or
        // replacement fails, the old receipt cannot restore a broader consent at launch.
        defaults.removeObject(forKey: Self.key)
        state = nil
        guard let value else {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            return
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try directory.setResourceValues(attributes)
        let saved = Saved(revision: UUID().uuidString, participation: value)
        try JSONEncoder().encode(saved).write(to: url, options: [.atomic, .completeFileProtection])
        defaults.set(saved.revision, forKey: Self.key)
        state = value
    }
}
