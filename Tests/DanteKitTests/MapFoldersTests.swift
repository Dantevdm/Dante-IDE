import Foundation
import Testing
@testable import DanteKit

struct MapFoldersTests {
    let files = ["README.md", ".claude/settings.json", "V1/infra/stack.yaml", "V1/infra/vpc.yaml", "V1/app.py",
                 "V2/infra/stack.yaml", "V2/api/main.go", "V2/web/index.html", "docs/plan.md"]

    @Test func listsFoldersWorthOffering() {
        let tree = MapFolders.tree(files)
        #expect(tree.map(\.name) == ["docs", "V1", "V2"])
        #expect(tree.first { $0.name == "V1" }?.files == 3)
        #expect(tree.first { $0.name == "V2" }?.children.map(\.path) == ["V2/api", "V2/infra", "V2/web"])
        // A file directly in V1 isn't a folder to pick.
        #expect(tree.first { $0.name == "V1" }?.children.map(\.name) == ["infra"])
    }

    @Test func leavesOutWhatsExcluded() {
        #expect(MapFolders.filter(files, excluding: ["V1"]).contains { $0.hasPrefix("V1/") } == false)
        #expect(MapFolders.filter(files, excluding: ["V2/web"]) == files.filter { $0 != "V2/web/index.html" })
        // A name that only starts the same isn't left out.
        #expect(MapFolders.filter(["V10/a.yaml"], excluding: ["V1"]) == ["V10/a.yaml"])
        #expect(MapFolders.filter(files, excluding: []) == files)
    }

    @Test func choosesFolders() {
        var excluded: Set<String> = []
        excluded = MapFolders.setting("V2/web", included: false, in: excluded)
        #expect(MapFolders.isExcluded("V2/web", in: excluded) && !MapFolders.isExcluded("V2", in: excluded))
        // Leaving out V2 takes in its folders' choices; including it again includes all of it.
        excluded = MapFolders.setting("V2", included: false, in: excluded)
        #expect(excluded == ["V2"])
        #expect(MapFolders.isExcluded("V2/api", in: excluded))
        excluded = MapFolders.setting("V2", included: true, in: excluded)
        #expect(excluded.isEmpty)

        let defaults = UserDefaults(suiteName: "MapFoldersTests")!
        let root = URL(filePath: "/home/me/shop")
        MapFolders.save(["V1"], root: root, defaults: defaults)
        #expect(MapFolders.load(root: root, defaults: defaults) == ["V1"])
        MapFolders.save([], root: root, defaults: defaults)
        #expect(MapFolders.load(root: root, defaults: defaults).isEmpty)
        defaults.removePersistentDomain(forName: "MapFoldersTests")
    }

    @Test func infrastructureLeavesOutExcludedFolders() {
        let templates = [
            "V1/infra/stack.yaml": "AWSTemplateFormatVersion: \"2010-09-09\"\nResources:\n  OldQueue:\n    Type: AWS::SQS::Queue\n",
            "V2/infra/stack.yaml": "AWSTemplateFormatVersion: \"2010-09-09\"\nResources:\n  OrdersQueue:\n    Type: AWS::SQS::Queue\n",
        ]
        let files = MapFolders.filter(Array(templates.keys), excluding: ["V1"])
        let infra = Infrastructure.detect(files: files.filter(Infrastructure.isCandidate)) { templates[$0] }
        let names = infra.resources.map(\.name)
        #expect(names.contains("OrdersQueue") && !names.contains("OldQueue"))
    }
}
