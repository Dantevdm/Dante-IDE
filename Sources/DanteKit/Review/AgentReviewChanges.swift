import Foundation

extension AgentReview {
    public struct GatherFailure: LocalizedError, Equatable {
        public let message: String
        public var errorDescription: String? { message }
    }

    /// git's empty tree: diffing against it shows every file as added, in a repository with no commits.
    static let emptyTree = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"

    /// The change for a scope, read with git in the repository at `git.root`; paths are the project's.
    public static func gather(_ scope: Scope, git: GitLocation) async throws -> Changes {
        let root = git.root
        let hasHead = await Shell.run(["git", "rev-parse", "--verify", "--quiet", "HEAD"], in: root).succeeded
        let diffArguments = ["git", "diff", "--no-color", "--no-ext-diff", "-M", "-U3"]
        var patch: String
        var base: String
        var withUntracked = true
        switch scope {
        case .uncommitted:
            patch = await Shell.run(diffArguments + [hasHead ? "HEAD" : emptyTree], in: root, trimming: false).stdout
            base = "HEAD"
        case .branch:
            guard hasHead else { throw GatherFailure(message: "This repository has no commits yet: review the uncommitted changes instead.") }
            let (from, name) = try await branchBase(in: root)
            patch = await Shell.run(diffArguments + [from], in: root, trimming: false).stdout
            base = name
        case .lastCommit:
            guard hasHead else { throw GatherFailure(message: "There's no commit to review yet.") }
            let parent = await Shell.run(["git", "rev-parse", "--verify", "--quiet", "HEAD^"], in: root).succeeded
            patch = await Shell.run(diffArguments + [parent ? "HEAD^" : emptyTree, "HEAD"], in: root, trimming: false).stdout
            base = await Shell.run(["git", "log", "-1", "--format=%h %s"], in: root).stdout
            withUntracked = false
        }
        var files = split(patch)
        var fingerprintText = patch
        if withUntracked {
            let listed = await Shell.run(["git", "ls-files", "--others", "--exclude-standard", "-z"], in: root, trimming: false)
            for path in listed.stdout.split(separator: "\0").map(String.init) where !path.isEmpty {
                let url = root.appending(path: path)
                guard let data = try? Data(contentsOf: url) else { continue }
                if data.count > 1_000_000 || data.contains(0) || String(data: data, encoding: .utf8) == nil {
                    var binary = UnifiedDiff()
                    binary.isBinary = true
                    files.append(ChangedFile(path: path, status: .added, diff: binary))
                } else {
                    let text = String(decoding: data, as: UTF8.self)
                    files.append(ChangedFile(path: path, status: .added, diff: .added(text)))
                    fingerprintText += "\n" + path + "\n" + text
                }
            }
        }
        files = files.map { file in
            var file = file
            file.path = git.projectPath(file.path)
            file.oldPath = file.oldPath.map(git.projectPath)
            file.skipped = skipReason(file)
            return file
        }
        .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        return Changes(scope: scope, base: base, files: files, fingerprint: fingerprint(fingerprintText))
    }

    /// Where the branch left the main branch: the merge base with origin's default branch, or
    /// main/master. On the main branch itself, what isn't pushed yet.
    static func branchBase(in root: URL) async throws -> (from: String, name: String) {
        let current = await Shell.run(["git", "rev-parse", "--abbrev-ref", "HEAD"], in: root).stdout
        var candidates: [String] = []
        let remoteHead = await Shell.run(["git", "symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD"], in: root)
        if remoteHead.succeeded, !remoteHead.stdout.isEmpty { candidates.append(remoteHead.stdout) }
        candidates += ["main", "master", "origin/main", "origin/master", "develop"]
        for candidate in candidates {
            let short = candidate.hasPrefix("origin/") ? String(candidate.dropFirst(7)) : candidate
            if short == current { continue }
            guard await Shell.run(["git", "rev-parse", "--verify", "--quiet", candidate], in: root).succeeded else { continue }
            let mergeBase = await Shell.run(["git", "merge-base", "HEAD", candidate], in: root)
            if mergeBase.succeeded, !mergeBase.stdout.isEmpty { return (mergeBase.stdout, short) }
        }
        let upstream = await Shell.run(["git", "rev-parse", "--verify", "--quiet", "@{upstream}"], in: root)
        if upstream.succeeded, !upstream.stdout.isEmpty {
            return (upstream.stdout, "what's pushed of \(current)")
        }
        throw GatherFailure(message: "\(current) is the main branch and has nothing to compare with: review the uncommitted changes or the last commit instead.")
    }
}

/// Reviews per project on this Mac (Application Support/Dante/reviews), the latest per scope.
/// Never in the repository.
public enum AgentReviewStore {
    public static func folder() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Dante/reviews")
    }

    public static func url(for root: URL, in folder: URL = folder()) -> URL {
        let path = root.standardizedFileURL.path
        return folder.appending(path: "\(root.lastPathComponent)-\(String(SecurityFinding.fnv(path), radix: 16)).json")
    }

    public static func load(for root: URL, in folder: URL = folder()) -> [AgentReview.Scope: AgentReview.Result] {
        guard let data = try? Data(contentsOf: url(for: root, in: folder)) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let list = try? decoder.decode([AgentReview.Result].self, from: data) else { return [:] }
        return Dictionary(list.map { ($0.scope, $0) }, uniquingKeysWith: { a, b in a.date > b.date ? a : b })
    }

    public static func save(_ results: [AgentReview.Scope: AgentReview.Result], for root: URL, in folder: URL = folder()) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(Array(results.values).sorted { $0.scope.rawValue < $1.scope.rawValue }) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: url(for: root, in: folder), options: .atomic)
    }
}
