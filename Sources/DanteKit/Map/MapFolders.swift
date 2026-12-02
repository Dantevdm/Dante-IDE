import Foundation

/// Folders left out of the Map, Home's sketch and diagrams made from the project: an old copy
/// of the system beside the new one (V1/ and V2/), samples, archives. Chosen per project on
/// this Mac; the files stay where they are and the rest of Dante still sees them.
public enum MapFolders {
    public struct Folder: Equatable, Sendable, Identifiable {
        /// Relative to the project ("V1", "V2/infra").
        public var path: String
        public var name: String
        public var files: Int
        /// Folders one level down that hold files, for picking part of a folder.
        public var children: [Folder]
        public var id: String { path }
    }

    /// The project's top-level folders (and their folders) that hold files, dot folders left out.
    public static func tree(_ files: [String]) -> [Folder] {
        var top: [String: (files: Int, children: [String: Int])] = [:]
        for file in files {
            let parts = file.split(separator: "/", omittingEmptySubsequences: true)
            guard parts.count > 1, !parts[0].hasPrefix(".") else { continue }
            let first = String(parts[0])
            var entry = top[first] ?? (0, [:])
            entry.files += 1
            if parts.count > 2, !parts[1].hasPrefix(".") { entry.children[String(parts[1]), default: 0] += 1 }
            top[first] = entry
        }
        return top.map { name, entry in
            Folder(path: name, name: name, files: entry.files,
                   children: entry.children.map { Folder(path: name + "/" + $0.key, name: $0.key, files: $0.value, children: []) }
                       .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The files outside every excluded folder.
    public static func filter(_ files: [String], excluding excluded: Set<String>) -> [String] {
        guard !excluded.isEmpty else { return files }
        let prefixes = excluded.map { $0 + "/" }
        return files.filter { file in !prefixes.contains { file.hasPrefix($0) } }
    }

    /// Whether a folder is left out, itself or through the folder it's in.
    public static func isExcluded(_ path: String, in excluded: Set<String>) -> Bool {
        excluded.contains(path) || excluded.contains { path.hasPrefix($0 + "/") }
    }

    /// Includes or leaves out a folder. Including one inside an excluded folder isn't possible
    /// (the outer choice wins), so including a top folder also forgets its folders' choices.
    public static func setting(_ path: String, included: Bool, in excluded: Set<String>) -> Set<String> {
        var result = excluded
        if included {
            result.remove(path)
            result = result.filter { !$0.hasPrefix(path + "/") }
        } else {
            result = result.filter { !$0.hasPrefix(path + "/") }
            result.insert(path)
        }
        return result
    }

    static func key(_ root: URL) -> String { "map.excluded." + root.standardizedFileURL.path }

    public static func load(root: URL, defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: key(root)) ?? [])
    }

    public static func save(_ excluded: Set<String>, root: URL, defaults: UserDefaults = .standard) {
        if excluded.isEmpty { defaults.removeObject(forKey: key(root)) } else { defaults.set(excluded.sorted(), forKey: key(root)) }
    }
}
