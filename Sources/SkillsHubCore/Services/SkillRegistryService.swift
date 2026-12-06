import Foundation

public enum SkillRegistryError: LocalizedError, Sendable {
    case invalidURL
    case networkError(String)
    case decodingError(String)
    case invalidGroupName
    case alreadyExists(URL)
    case gitCloneFailed(String)
    case skillNotFoundInRepository(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "无效的技能市场请求地址。"
        case .networkError(let detail):
            return "网络请求失败：\(detail)"
        case .decodingError(let detail):
            return "解析技能市场数据失败：\(detail)"
        case .invalidGroupName:
            return "无效的分组名称，不能包含路径分隔符或 '.'。"
        case .alreadyExists(let url):
            return "目标目录已存在，已取消覆盖：\(url.path)"
        case .gitCloneFailed(let detail):
            return "克隆仓库失败：\(detail)"
        case .skillNotFoundInRepository(let skillId):
            return "在源仓库中未找到包含 SKILL.md 的目录（\(skillId)）。"
        }
    }
}

public final class SkillRegistryService: Sendable {
    private let session: URLSession
    private let baseURLString: String

    public init(
        session: URLSession = .shared,
        baseURLString: String = "https://skills.sh"
    ) {
        self.session = session
        self.baseURLString = baseURLString
    }

    // MARK: - Remote Registry API

    public func fetchLeaderboard(_ leaderboard: RegistryLeaderboard, page: Int = 0) async throws -> [RegistrySkillItem] {
        guard let url = URL(string: "\(baseURLString)/api/skills/\(leaderboard.rawValue)/\(page)") else {
            throw SkillRegistryError.invalidURL
        }
        let data = try await fetchData(from: url)
        return try Self.decodeSkillsResponse(from: data)
    }

    public func search(query: String, limit: Int = 30) async throws -> [RegistrySkillItem] {
        var components = URLComponents(string: "\(baseURLString)/api/search")
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        guard let url = components?.url else {
            throw SkillRegistryError.invalidURL
        }
        let data = try await fetchData(from: url)
        return try Self.decodeSkillsResponse(from: data)
    }

    public func fetchPreviewMarkdown(for item: RegistrySkillItem) async -> String? {
        let candidatePaths = [
            "skills/\(item.skillId)/SKILL.md",
            "\(item.skillId)/SKILL.md",
            ".agents/skills/\(item.skillId)/SKILL.md",
            ".claude/skills/\(item.skillId)/SKILL.md",
            "skills/.curated/\(item.skillId)/SKILL.md",
            "SKILL.md"
        ]

        for branch in ["main", "master"] {
            for relativePath in candidatePaths {
                guard let url = URL(string: "https://raw.githubusercontent.com/\(item.source)/\(branch)/\(relativePath)") else {
                    continue
                }
                var request = URLRequest(url: url)
                request.timeoutInterval = 8
                do {
                    let (data, response) = try await session.data(for: request)
                    if let http = response as? HTTPURLResponse,
                       (200..<300).contains(http.statusCode),
                       let content = String(data: data, encoding: .utf8),
                       !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return content
                    }
                } catch {
                    continue
                }
            }
        }
        return nil
    }

    // MARK: - Installation into SSOT (~/skills/<group>/<skillId>)

    public func install(
        _ item: RegistrySkillItem,
        into skillsRootURL: URL,
        group: String,
        cloneURLOverride: URL? = nil
    ) throws -> URL {
        let trimmedGroup = group.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedGroup.isEmpty,
              !trimmedGroup.contains("/"),
              !trimmedGroup.contains(".."),
              !trimmedGroup.hasPrefix(".") else {
            throw SkillRegistryError.invalidGroupName
        }

        let fm = FileManager.default
        let groupURL = skillsRootURL.appendingPathComponent(trimmedGroup, isDirectory: true)
        let destinationURL = groupURL.appendingPathComponent(item.skillId, isDirectory: true)
        if fm.fileExists(atPath: destinationURL.path) {
            throw SkillRegistryError.alreadyExists(destinationURL)
        }

        let tempRoot = fm.temporaryDirectory
            .appendingPathComponent("SkillsHubRegistryInstall-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempRoot) }
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)

        let cloneTarget = tempRoot.appendingPathComponent("repo", isDirectory: true)
        let remoteURLString = cloneURLOverride?.path ?? "https://github.com/\(item.source).git"

        try runGitClone(from: remoteURLString, to: cloneTarget)

        guard let sourceSkillDir = Self.locateSkillDirectory(in: cloneTarget, skillId: item.skillId) else {
            throw SkillRegistryError.skillNotFoundInRepository(item.skillId)
        }

        try fm.createDirectory(at: groupURL, withIntermediateDirectories: true)
        try fm.copyItem(at: sourceSkillDir, to: destinationURL)
        return destinationURL
    }

    public static func locateSkillDirectory(in repoRoot: URL, skillId: String) -> URL? {
        let fm = FileManager.default
        let candidates = [
            repoRoot.appendingPathComponent("skills/\(skillId)", isDirectory: true),
            repoRoot.appendingPathComponent(skillId, isDirectory: true),
            repoRoot.appendingPathComponent(".agents/skills/\(skillId)", isDirectory: true),
            repoRoot.appendingPathComponent(".claude/skills/\(skillId)", isDirectory: true),
            repoRoot.appendingPathComponent("skills/.curated/\(skillId)", isDirectory: true)
        ]

        for candidate in candidates {
            let mdURL = candidate.appendingPathComponent("SKILL.md")
            if fm.fileExists(atPath: mdURL.path) {
                return candidate
            }
        }

        if let enumerator = fm.enumerator(
            at: repoRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsPackageDescendants]
        ) {
            while let url = enumerator.nextObject() as? URL {
                let name = url.lastPathComponent
                if name == ".git" || name == "node_modules" {
                    enumerator.skipDescendants()
                    continue
                }
                if name == skillId {
                    let mdURL = url.appendingPathComponent("SKILL.md")
                    if fm.fileExists(atPath: mdURL.path) {
                        return url
                    }
                }
            }
        }

        let rootSkillMD = repoRoot.appendingPathComponent("SKILL.md")
        if fm.fileExists(atPath: rootSkillMD.path) {
            return repoRoot
        }

        return nil
    }

    // MARK: - Helpers

    private func fetchData(from url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw SkillRegistryError.networkError("HTTP \(http.statusCode)")
            }
            return data
        } catch let error as SkillRegistryError {
            throw error
        } catch {
            throw SkillRegistryError.networkError(error.localizedDescription)
        }
    }

    public static func decodeSkillsResponse(from data: Data) throws -> [RegistrySkillItem] {
        struct RawItem: Decodable {
            let id: String?
            let source: String
            let skillId: String
            let name: String
            let installs: Int
            let isOfficial: Bool?
        }
        struct RawResponse: Decodable {
            let skills: [RawItem]
        }

        do {
            let decoded = try JSONDecoder().decode(RawResponse.self, from: data)
            return decoded.skills.map {
                RegistrySkillItem(
                    id: $0.id,
                    source: $0.source,
                    skillId: $0.skillId,
                    name: $0.name,
                    installs: $0.installs,
                    isOfficial: $0.isOfficial ?? false
                )
            }
        } catch {
            throw SkillRegistryError.decodingError(error.localizedDescription)
        }
    }

    private func runGitClone(from remote: String, to destination: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["clone", "--depth", "1", remote, destination.path]

        let stderrPipe = Pipe()
        process.standardOutput = Pipe()
        process.standardError = stderrPipe

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let stderrText = String(data: stderrData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "未知错误"
            throw SkillRegistryError.gitCloneFailed(stderrText)
        }
    }
}
