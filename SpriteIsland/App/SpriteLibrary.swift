import CoreGraphics
import CryptoKit
import Foundation
import Observation

struct SpriteSettings: Codable, Equatable {
    var zoom = 1.0
    var position = SpritePosition()
    var speed = PoseSpeed.supported.first ?? .regular
}

struct SpriteEntry: Identifiable, Codable {
    let id: String
    let name: String
    let sprite: Sprite
    let duration: TimeInterval?
    fileprivate let added: Date?
    var settings = SpriteSettings()
    var thumbnail: CGImage?
    var isStarter: Bool { added == nil }

    // Keep each original separate from the compact index and frequently edited settings.
    private enum CodingKeys: CodingKey { case id, name, sprite, duration, added }
    fileprivate var settingsKey: String { "spriteSettings.\(id)" }
    private static let root = URL.applicationSupportDirectory.appending(path: "Sprites")
    fileprivate var folder: URL { Self.root.appending(path: id) }

    private static func starter(_ name: String) throws -> SpriteEntry {
        let result = try Importer.read(starterData(name))
        let position = SpritePosition(trailing: name == "Clover" || name == "Sunny")
        return SpriteEntry(id: name, name: name, sprite: result.sprite, duration: result.preview?.duration,
                           added: nil, settings: SpriteSettings(position: position),
                           thumbnail: result.preview?.image(at: 0) ?? result.sprite.images.first)
    }

    private static func starterData(_ name: String) throws -> Data {
        guard let url = Bundle.main.url(forResource: name, withExtension: "gif", subdirectory: "Starters")
        else { throw SpriteImportError.unreadable }
        return try Data(contentsOf: url)
    }

    fileprivate func preview() throws -> GIFPreview? {
        guard sprite.count > 1 else { return nil }
        if isStarter { return try Importer.preview(Self.starterData(name)) }
        let url = folder.appending(path: "original")
        // The compact poses remain usable if a legacy or damaged import lacks a readable original.
        return try? Importer.preview(Data(contentsOf: url, options: .mappedIfSafe))
    }

    fileprivate func save(original: Data?) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            try original?.write(to: folder.appending(path: "original"), options: .atomic)
            try PropertyListEncoder().encode(self).write(to: folder.appending(path: "entry.plist"), options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    fileprivate static func load(active: SpriteActivity.ContentState?) throws -> [SpriteEntry] {
        let starters = try ["Mochi", "Clover", "Jelly", "Sunny"].map(starter)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if UserDefaults.standard.string(forKey: "selectedSpriteID") == nil {
            try migrate(active: active)
        }
        let folders = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        let decoder = PropertyListDecoder()
        let imports = folders.compactMap { folder -> SpriteEntry? in
            guard let data = try? Data(contentsOf: folder.appending(path: "entry.plist")),
                  var item = try? decoder.decode(SpriteEntry.self, from: data),
                  item.id == folder.lastPathComponent, !item.isStarter,
                  let frame = item.sprite.images.first else { return nil }
            item.thumbnail = frame
            return item
        }.sorted { ($0.added ?? .distantPast) > ($1.added ?? .distantPast) }
        return (starters + imports).map { entry in
            var item = entry
            if let data = UserDefaults.standard.data(forKey: item.settingsKey),
               let saved = try? decoder.decode(SpriteSettings.self, from: data) {
                item.settings = saved
                if !PoseSpeed.supported.contains(saved.speed) { item.settings.speed = .regular }
            }
            return item
        }
    }

    private static func migrate(active: SpriteActivity.ContentState?) throws {
        struct SavedGIF: Decodable { let sprite: Sprite; let data: Data }
        let prefs = UserDefaults.standard
        let url = URL.applicationSupportDirectory.appending(path: "LastGIF.plist")
        let gif = (try? Data(contentsOf: url, options: .mappedIfSafe))
            .flatMap { try? PropertyListDecoder().decode(SavedGIF.self, from: $0) }
        let saved = prefs.data(forKey: "lastSprite").flatMap { try? JSONDecoder().decode(Sprite.self, from: $0) }
            ?? gif?.sprite
        var candidates = [saved].compactMap { $0 }
        if let active, active.sprite != saved { candidates.append(active.sprite) }
        for sprite in candidates where !sprite.images.isEmpty {
            let data = gif?.sprite == sprite ? gif?.data : nil
            guard !isOldExample(sprite, original: data) else { continue }
            let live = active?.sprite == sprite ? active : nil
            let isSaved = sprite == saved
            var settings = SpriteSettings(zoom: live?.zoom ?? 1, position: live?.position ?? SpritePosition(),
                                          speed: live?.speed ?? SpriteSettings().speed)
            if isSaved {
                settings.zoom = prefs.object(forKey: "spriteZoom") as? Double ?? settings.zoom
                settings.position.x = prefs.object(forKey: "spriteX") as? Double ?? settings.position.x
                settings.position.y = prefs.object(forKey: "spriteY") as? Double ?? settings.position.y
                settings.position.trailing = prefs.object(forKey: "trailingSprite") as? Bool ?? settings.position.trailing
                if let speed = prefs.object(forKey: "poseSpeed") as? Int {
                    settings.speed = PoseSpeed(rawValue: speed) ?? settings.speed
                }
            }
            let preview = data.flatMap { try? Importer.preview($0) }
            let item = SpriteEntry(id: isSaved ? "previous" : "live", name: isSaved ? "My sprite" : "Live sprite",
                                   sprite: sprite, duration: preview?.duration ?? live?.gifDuration, added: Date())
            try item.save(original: data)
            prefs.set(try PropertyListEncoder().encode(settings), forKey: item.settingsKey)
        }
        prefs.removeObject(forKey: "lastSprite")
        if gif != nil { try? FileManager.default.removeItem(at: url) }
    }

    // The old app also saved its bundled Example.gif as if it were a user import.
    private static func isOldExample(_ sprite: Sprite, original: Data?) -> Bool {
        func digest(_ bytes: Data) -> String {
            SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        }
        if let original {
            return digest(original) == "91a67cdb079350c84482a17b4143b9d66dff310c9885cbe4dcc0815f3890d8e6"
        }
        guard let pixels = try? (sprite.pixels as NSData).decompressed(using: .zlib) as Data else { return false }
        return digest(pixels) == "3eb4a1549eab2f6570fb522ac9bd8aec284b1d36ba06e5efe0378be5a39e6ead"
    }
}

@MainActor @Observable final class SpriteLibrary {
    private(set) var items: [SpriteEntry] = []
    private(set) var original: GIFPreview?
    private var selectedID: String?
    var selected: SpriteEntry? { items.first { $0.id == selectedID } }

    var settings: SpriteSettings {
        get { selected?.settings ?? SpriteSettings() }
        set {
            guard let index = items.firstIndex(where: { $0.id == selectedID }) else { return }
            items[index].settings = newValue
            UserDefaults.standard.set(try? PropertyListEncoder().encode(newValue), forKey: items[index].settingsKey)
        }
    }

    func restore(active: SpriteActivity.ContentState?) async throws {
        guard items.isEmpty else { return }
        items = try await Task.detached { try SpriteEntry.load(active: active) }.value
        let id = UserDefaults.standard.string(forKey: "selectedSpriteID")
        if let entry = items.first(where: { $0.id == id }) ?? items.first(where: { !$0.isStarter }) ?? items.first {
            try await select(entry)
        }
    }

    private func activate(_ item: SpriteEntry, preview: GIFPreview?) {
        original = preview
        selectedID = item.id
        UserDefaults.standard.set(item.id, forKey: "selectedSpriteID")
    }

    func select(_ item: SpriteEntry) async throws {
        guard item.id != selectedID, items.contains(where: { $0.id == item.id }) else { return }
        let preview = try await Task.detached { try item.preview() }.value
        activate(item, preview: preview)
    }

    func add(_ data: Data, name: String?) async throws {
        var title = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if title.isEmpty {
            let names = Set(items.map(\.name))
            var number = 1
            while names.contains("My sprite \(number)") { number += 1 }
            title = "My sprite \(number)"
        }
        let (item, preview) = try await Task.detached { [title] in
            let result = try Importer.read(data)
            let entry = SpriteEntry(id: UUID().uuidString, name: title,
                                    sprite: result.sprite, duration: result.preview?.duration, added: Date(),
                                    thumbnail: result.sprite.images.first)
            try entry.save(original: data)
            return (entry, result.preview)
        }.value
        items.insert(item, at: items.firstIndex { !$0.isStarter } ?? items.endIndex)
        activate(item, preview: preview)
    }

    func remove(_ item: SpriteEntry) async throws {
        guard !item.isStarter, items.contains(where: { $0.id == item.id }) else { return }
        let replacement = selectedID == item.id ? items.first : nil
        let preview = try await Task.detached {
            let preview = try replacement?.preview()
            try FileManager.default.removeItem(at: item.folder)
            return preview
        }.value
        items.removeAll { $0.id == item.id }
        UserDefaults.standard.removeObject(forKey: item.settingsKey)
        if let replacement { activate(replacement, preview: preview) }
    }
}
