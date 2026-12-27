import Foundation

@MainActor
public final class BookmarkStore {
    public static let shared = BookmarkStore()
    private let defaults: UserDefaults
    private let key: String
    public private(set) var bookmarks: [VideoBookmark] = []
    public var onChange: (() -> Void)?

    public init(defaults: UserDefaults = .standard, key: String = "TubeStreamBookmarksV1") {
        self.defaults = defaults
        self.key = key
        load()
    }

    public func add(title: String, urlString: String, seconds: Int, note: String, tab: ServiceTab) {
        let bm = VideoBookmark(
            title: title,
            urlString: urlString,
            timestampSeconds: max(0, seconds),
            note: note,
            tabRawValue: tab.rawValue,
            createdAt: Date()
        )
        bookmarks.insert(bm, at: 0)
        save()
    }

    public func remove(id: UUID) {
        bookmarks.removeAll { $0.id == id }
        save()
    }

    private func load() {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([VideoBookmark].self, from: data) else { return }
        bookmarks = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            defaults.set(data, forKey: key)
        }
        onChange?()
    }
}
