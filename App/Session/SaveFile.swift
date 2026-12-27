import Foundation

/// One thing kept in one file in Application Support. It is written a moment after the last change (0.3 s), and there is never
/// half of it. When the app goes to the background, iOS leaves it enough time for that.
@MainActor
final class SaveFile<Value: Codable> {
    private let url: URL
    private var pending: Value?
    private var waiting: Task<Void, Never>?

    init(_ name: String) {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        url = folder.appendingPathComponent(name)
    }

    func save(_ value: Value) {
        pending = value
        waiting?.cancel()
        waiting = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    /// Writes a waiting change right now.
    func flush() {
        waiting?.cancel()
        guard let value = pending else { return }
        pending = nil
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    func read() -> Value? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    func clear() {
        waiting?.cancel()
        pending = nil
        try? FileManager.default.removeItem(at: url)
    }
}
