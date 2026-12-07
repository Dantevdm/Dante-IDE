import Foundation
import Testing
@testable import DanteKit

struct AgentReviewTests {
    let patch = """
        diff --git a/shop/orders.py b/shop/orders.py
        index 1111111..2222222 100644
        --- a/shop/orders.py
        +++ b/shop/orders.py
        @@ -1,4 +1,5 @@
         def total(order):
        -    return sum(order.items)
        +    items = order.items
        +    return sum(i.price for i in items)

         def ship(order):
        diff --git a/web/new.ts b/web/new.ts
        new file mode 100644
        index 0000000..3333333
        --- /dev/null
        +++ b/web/new.ts
        @@ -0,0 +1,2 @@
        +export const a = 1
        +export const b = 2
        diff --git a/old.txt b/renamed.txt
        similarity index 100%
        rename from old.txt
        rename to renamed.txt
        diff --git a/logo.png b/logo.png
        Binary files a/logo.png and b/logo.png differ
        diff --git a/package-lock.json b/package-lock.json
        --- a/package-lock.json
        +++ b/package-lock.json
        @@ -1 +1 @@
        -{}
        +{ }
        """

    var changes: AgentReview.Changes {
        let files = AgentReview.split(patch).map { file -> AgentReview.ChangedFile in
            var file = file
            file.skipped = AgentReview.skipReason(file)
            return file
        }
        return AgentReview.Changes(scope: .uncommitted, base: "HEAD", files: files, fingerprint: "f")
    }

    @Test func splitsGitsDiffIntoFiles() {
        let files = AgentReview.split(patch)
        #expect(files.map(\.path) == ["shop/orders.py", "web/new.ts", "renamed.txt", "logo.png", "package-lock.json"])
        #expect(files[0].status == .modified && files[0].diff.added == 2 && files[0].diff.removed == 1)
        #expect(files[1].status == .added)
        #expect(files[2].status == .renamed && files[2].oldPath == "old.txt")
        #expect(files[3].diff.isBinary)
        #expect(changes.reviewed.map(\.path) == ["shop/orders.py", "web/new.ts", "renamed.txt"])
        #expect(AgentReview.skipReason(files[4]) == "lockfile")
        #expect(files[0].touches(line: 3) && !files[0].touches(line: 40))
    }

    @Test func numbersLinesForTheReviewer() {
        let text = AgentReview.numbered(AgentReview.split(patch)[0])
        #expect(text.contains("+    2 |     items = order.items"))
        #expect(text.contains("-      |     return sum(order.items)"))
        #expect(text.contains("     1 | def total(order):"))
        let brief = AgentReview.brief(changes, project: "shop", instructions: "Prices are in cents.")
        #expect(brief.contains("Prices are in cents.") && brief.contains("### web/new.ts") && !brief.contains("package-lock"))
    }

    @Test func readsTheReviewersReply() {
        let reply = """
            Here's my review.
            ```json
            {"summary": "Totals now use prices.", "files": [{"path": "./shop/orders.py", "summary": "Sums prices {not items}"}],
             "diagram": "```mermaid\\nflowchart LR\\n  A --> B\\n```",
             "comments": [
               {"path": "shop/orders.py", "line": "3", "severity": "major", "kind": "correctness", "title": "Missing price breaks the total",
                "body": "An item without a price raises.", "original": "    return sum(i.price for i in items)", "suggestion": "    return sum(i.price or 0 for i in items)"},
               {"path": "elsewhere.py", "line": 1, "title": "Not in the change"},
               {"file": "web/new.ts", "line": 2, "severity": "nit", "title": "Name b better", "original": "", "suggestion": "x"}
             ]}
            ```
            """
        let result = AgentReview.read(reply, changes: changes, reviewer: "Codex")
        #expect(result?.summary == "Totals now use prices.")
        #expect(result?.files.first { $0.path == "shop/orders.py" }?.summary == "Sums prices {not items}")
        #expect(result?.diagram == "flowchart LR\n  A --> B")
        #expect(result?.comments.count == 2)
        let first = result?.comments.first
        #expect(first?.severity == .blocker && first?.kind == .bug && first?.line == 3 && first?.canApply == true && first?.source == "Codex")
        // No original to match, so no one-click fix.
        #expect(result?.comments.last?.canApply == false && result?.comments.last?.severity == .nit)
        #expect(result?.skipped["package-lock.json"] == "lockfile")
        #expect(result?.tally == "1 blocker, 1 nit")
        #expect(AgentReview.read("I couldn't review this.", changes: changes, reviewer: "Codex") == nil)
    }

    @Test func appliesAFixWhereTheLinesStillAre() {
        let comment = AgentReview.Comment(path: "a.py", line: 6, severity: .issue, kind: .bug, title: "t", body: "",
                                          original: "x = 1  \n", suggestion: "x = 2", source: "Claude")
        let text = "x = 1\ny = 0\n\n\n\nx = 1\nz = 3\n"
        // The copy nearest line 6 changes, trailing spaces aside.
        #expect(AgentReview.applying(comment, to: text) == "x = 1\ny = 0\n\n\n\nx = 2\nz = 3\n")
        #expect(AgentReview.applying(comment, to: "x = 5\n") == nil)
        let windows = AgentReview.applying(comment, to: "a\r\nx = 1\r\n")
        #expect(windows == "a\r\nx = 2\r\n")
    }

    @Test func scansAddedLinesForSecurity() {
        let file = AgentReview.ChangedFile(path: "src/run.js", status: .added, diff: .added("const code = input\neval(code)\n"))
        let comments = AgentReview.scanned(AgentReview.Changes(scope: .uncommitted, base: "HEAD", files: [file], fingerprint: "f"))
        #expect(comments.contains { $0.line == 2 && $0.kind == .security && $0.source == "Security scan" && $0.severity == .blocker })
    }

    @Test func showsOpenCommentsInTheEditor() {
        var resolved = AgentReview.Comment(path: "a.py", line: 2, severity: .nit, kind: .style, title: "old", body: "", source: "Codex")
        resolved.state = .resolved
        let open = AgentReview.Comment(path: "a.py", line: 2, endLine: 3, severity: .blocker, kind: .bug, title: "Breaks", body: "", source: "Codex")
        let found = AgentReview.diagnostics([resolved, open], path: "a.py", lineCount: 5)
        #expect(found.count == 1 && found[0].severity == .warning && found[0].range.start.line == 1 && found[0].range.end.line == 2)
    }

    @Test func gathersEachScopeFromGit() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "agent-review-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        func git(_ arguments: String...) async { _ = await Shell.run(["git", "-c", "user.name=Ana", "-c", "user.email=ana@example.com"] + arguments, in: root) }
        await git("init", "-q", "-b", "main")
        try "one\n".write(to: root.appending(path: "a.txt"), atomically: true, encoding: .utf8)
        await git("add", ".")
        await git("commit", "-q", "-m", "First")
        await git("checkout", "-q", "-b", "feature")
        try "one\ntwo\n".write(to: root.appending(path: "a.txt"), atomically: true, encoding: .utf8)
        await git("commit", "-qam", "Second")
        try "new\n".write(to: root.appending(path: "b.txt"), atomically: true, encoding: .utf8)

        let location = GitLocation(root: root)
        let uncommitted = try await AgentReview.gather(.uncommitted, git: location)
        #expect(uncommitted.files.map(\.path) == ["b.txt"])
        let branch = try await AgentReview.gather(.branch, git: location)
        #expect(branch.base == "main" && branch.files.map(\.path) == ["a.txt", "b.txt"])
        let last = try await AgentReview.gather(.lastCommit, git: location)
        #expect(last.files.map(\.path) == ["a.txt"] && last.base.hasSuffix("Second"))
        // A project inside the repository sees its own paths.
        let nested = try await AgentReview.gather(.lastCommit, git: GitLocation(root: root, prefix: "Code/"))
        #expect(nested.files.map(\.path) == ["Code/a.txt"])
        #expect(uncommitted.fingerprint != branch.fingerprint)
    }

    @Test func readsTheProjectsInstructions() {
        #expect(CodeReview.Policy.parse(projectYAML: "review:\n  instructions: Prices are in cents.\n").instructions == "Prices are in cents.")
        #expect(CodeReview.Policy.parse(projectYAML: "review:\n  instructions:\n    - One\n    - Two\n").instructions == "- One\n- Two")
        #expect(CodeReview.Policy.parse(projectYAML: "review:\n  required: 2\n").instructions == nil)
    }

    @Test func keepsReviewsPerProject() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "agent-review-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let root = URL(filePath: "/home/me/shop")
        let result = AgentReview.Result(scope: .branch, base: "main", reviewer: "Claude", summary: "Fine", files: [], comments: [], fingerprint: "f")
        AgentReviewStore.save([.branch: result], for: root, in: folder)
        #expect(AgentReviewStore.load(for: root, in: folder)[.branch]?.summary == "Fine")
        #expect(AgentReviewStore.load(for: URL(filePath: "/home/me/other"), in: folder).isEmpty)
    }
}
