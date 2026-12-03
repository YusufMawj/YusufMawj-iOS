import Foundation

struct Track: Codable, Identifiable, Hashable {
    var id: String { url }
    var title: String
    var subtitle: String
    var url: String
    var isVideo: Bool
}

final class Store: ObservableObject {
    @Published var favorites: [Track] = [] { didSet { save("mawj.favorites", favorites) } }
    @Published var history: [Track] = [] { didSet { save("mawj.history", history) } }

    init() {
        favorites = load("mawj.favorites")
        history = load("mawj.history")
    }

    private func save(_ key: String, _ list: [Track]) {
        if let d = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(d, forKey: key)
        }
    }

    private func load(_ key: String) -> [Track] {
        guard let d = UserDefaults.standard.data(forKey: key),
              let l = try? JSONDecoder().decode([Track].self, from: d) else { return [] }
        return l
    }

    func isFavorite(_ t: Track) -> Bool { favorites.contains { $0.url == t.url } }

    func toggleFavorite(_ t: Track) {
        if let i = favorites.firstIndex(where: { $0.url == t.url }) {
            favorites.remove(at: i)
        } else {
            favorites.insert(t, at: 0)
        }
    }

    func addHistory(_ t: Track) {
        history.removeAll { $0.url == t.url }
        history.insert(t, at: 0)
        if history.count > 100 { history = Array(history.prefix(100)) }
    }

    func clearHistory() { history = [] }
}
