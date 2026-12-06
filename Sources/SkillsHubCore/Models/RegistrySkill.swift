import Foundation

public enum RegistryLeaderboard: String, CaseIterable, Identifiable, Sendable {
    case allTime = "all-time"
    case trending = "trending"
    case hot = "hot"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .allTime:
            return "All Time"
        case .trending:
            return "Trending (24h)"
        case .hot:
            return "Hot"
        }
    }

    public var systemImage: String {
        switch self {
        case .allTime:
            return "trophy"
        case .trending:
            return "chart.line.uptrend.xyaxis"
        case .hot:
            return "flame"
        }
    }
}

public struct RegistrySkillItem: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let source: String
    public let skillId: String
    public let name: String
    public let installs: Int
    public let isOfficial: Bool

    public init(
        id: String? = nil,
        source: String,
        skillId: String,
        name: String,
        installs: Int,
        isOfficial: Bool = false
    ) {
        self.id = id ?? "\(source)/\(skillId)"
        self.source = source
        self.skillId = skillId
        self.name = name
        self.installs = installs
        self.isOfficial = isOfficial
    }

    public var formattedInstalls: String {
        if installs >= 1_000_000 {
            return String(format: "%.1fM", Double(installs) / 1_000_000.0)
        }
        if installs >= 1_000 {
            return String(format: "%.1fK", Double(installs) / 1_000.0)
        }
        return "\(installs)"
    }

    public var githubURL: URL? {
        URL(string: "https://github.com/\(source)")
    }

    public var skillsShURL: URL? {
        URL(string: "https://skills.sh/\(source)/\(skillId)")
    }
}
