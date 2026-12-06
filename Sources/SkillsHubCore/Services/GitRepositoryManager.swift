import Foundation

public struct GitChangedFile: Identifiable, Hashable, Sendable {
    public let id: String
    public let statusCode: String
    public let path: String

    public init(statusCode: String, path: String) {
        self.id = "\(statusCode):\(path)"
        self.statusCode = statusCode
        self.path = path
    }
}

public struct GitStatusSnapshot: Equatable, Sendable {
    public let isGitRepository: Bool
    public let branch: String?
    public let hasRemote: Bool
    public let changedFiles: [GitChangedFile]
    public let lastCommitSummary: String?

    public static let notARepository = GitStatusSnapshot(
        isGitRepository: false,
        branch: nil,
        hasRemote: false,
        changedFiles: [],
        lastCommitSummary: nil
    )
}

public enum GitCommandError: LocalizedError {
    case commandFailed(String)

    public var errorDescription: String? {
        switch self {
        case .commandFailed(let message):
            return message
        }
    }
}

/// Manages Git status, commit, and push operations for the unified `~/my-skills/` repository.
public struct GitRepositoryManager: Sendable {
    public let repositoryURL: URL

    public init(
        repositoryURL: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".my-skills", isDirectory: true)
    ) {
        self.repositoryURL = repositoryURL
    }

    public func inspectStatus() -> GitStatusSnapshot {
        let check = runGit(["rev-parse", "--is-inside-work-tree"])
        guard check.exitCode == 0,
              check.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "true" else {
            return .notARepository
        }

        let branchOut = runGit(["rev-parse", "--abbrev-ref", "HEAD"])
        let branch = branchOut.exitCode == 0
            ? branchOut.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            : nil

        let remoteOut = runGit(["remote"])
        let hasRemote = remoteOut.exitCode == 0
            && !remoteOut.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        let logOut = runGit(["log", "-1", "--oneline"])
        let lastCommit = logOut.exitCode == 0
            ? logOut.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            : nil

        let statusOut = runGit(["status", "--porcelain"])
        let changedFiles: [GitChangedFile]
        if statusOut.exitCode == 0 {
            changedFiles = statusOut.stdout
                .components(separatedBy: "\n")
                .filter { $0.count >= 4 }
                .map { line in
                    let code = String(line.prefix(2)).trimmingCharacters(in: .whitespaces)
                    let filePath = String(line.dropFirst(3))
                    return GitChangedFile(statusCode: code.isEmpty ? "M" : code, path: filePath)
                }
        } else {
            changedFiles = []
        }

        return GitStatusSnapshot(
            isGitRepository: true,
            branch: branch,
            hasRemote: hasRemote,
            changedFiles: changedFiles,
            lastCommitSummary: lastCommit?.isEmpty == true ? nil : lastCommit
        )
    }

    public func initializeRepository() throws {
        let result = runGit(["init"])
        guard result.exitCode == 0 else {
            throw GitCommandError.commandFailed(result.combinedOutput)
        }
    }

    public func commitAll(message: String) throws {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw GitCommandError.commandFailed("请输入提交说明（Commit Message）")
        }

        let addResult = runGit(["add", "-A"])
        guard addResult.exitCode == 0 else {
            throw GitCommandError.commandFailed(addResult.combinedOutput)
        }

        let commitResult = runGit(["commit", "-m", trimmed])
        guard commitResult.exitCode == 0 else {
            throw GitCommandError.commandFailed(commitResult.combinedOutput)
        }
    }

    public func push() throws {
        let result = runGit(["push"])
        guard result.exitCode == 0 else {
            throw GitCommandError.commandFailed(result.combinedOutput)
        }
    }

    public static func cloneRepository(from remoteURL: String, to destinationURL: URL) throws {
        let trimmedURL = remoteURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty else {
            throw GitCommandError.commandFailed("请输入有效的 Git 仓库地址")
        }

        let fm = FileManager.default
        if fm.fileExists(atPath: destinationURL.path) {
            let contents = (try? fm.contentsOfDirectory(atPath: destinationURL.path)) ?? []
            if !contents.isEmpty {
                throw GitCommandError.commandFailed("目标目录非空，无法克隆：\(destinationURL.path)")
            }
        } else {
            try fm.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["clone", trimmedURL, destinationURL.path]

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let stderr = String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let stdout = String(data: stdoutPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let msg = [stderr, stdout]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
            throw GitCommandError.commandFailed(msg.isEmpty ? "git clone 失败" : msg)
        }
    }

    // MARK: - Process Runner

    private struct CommandResult {
        let exitCode: Int32
        let stdout: String
        let stderr: String

        var combinedOutput: String {
            let text = [stderr, stdout]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
            return text.isEmpty ? "Git 命令执行失败（退出码 \(exitCode)）" : text
        }
    }

    private func runGit(_ arguments: [String]) -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", repositoryURL.path] + arguments

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
            process.waitUntilExit()
            let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            return CommandResult(
                exitCode: process.terminationStatus,
                stdout: String(data: stdoutData, encoding: .utf8) ?? "",
                stderr: String(data: stderrData, encoding: .utf8) ?? ""
            )
        } catch {
            return CommandResult(exitCode: -1, stdout: "", stderr: error.localizedDescription)
        }
    }
}
