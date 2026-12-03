import Foundation

enum StatusCache {
    private static let key = "githubStatusReading"
    private static var sharedContainer: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "BranchWatchAppGroup") as? String,
              !group.isEmpty else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }

    private static var file: URL? { sharedContainer?.appending(path: "status.json") }

    static func sharedWatchedIDs() -> Set<String>? {
        guard let path = sharedContainer?.appending(path: "watched-services.json"),
              let data = try? Data(contentsOf: path) else { return nil }
        return try? JSONDecoder().decode(Set<String>.self, from: data)
    }

    @discardableResult
    static func shareWatchedIDs(_ ids: Set<String>) -> Bool {
        guard let path = sharedContainer?.appending(path: "watched-services.json"),
              let data = try? JSONEncoder().encode(ids.sorted()) else { return false }
        do {
            try data.write(to: path, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func sharedReading() -> StatusReading? {
        guard let file, let data = try? Data(contentsOf: file) else { return nil }
        return decode(data)
    }

    static func localReading() -> StatusReading? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return decode(data)
    }

    static func save(_ reading: StatusReading, share: Bool = false) {
        guard let data = try? JSONEncoder().encode(reading) else { return }
        UserDefaults.standard.set(data, forKey: key)
        if share, let file {
            try? data.write(to: file, options: .atomic)
        }
    }

    private static func decode(_ data: Data) -> StatusReading? {
        try? JSONDecoder().decode(StatusReading.self, from: data)
    }
}
