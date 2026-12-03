import Foundation
import UIKit
import CryptoKit
import ImageIO

/// Downloadable content that does not ship inside the app: the photos of the
/// full course, and optional cuisines. A pack is one file in our LPK1 format
/// ("LPK1" | uint32 LE header length | header JSON | file bytes), downloaded
/// once, checked against its SHA-256 and then read offline straight from disk.
struct ContentPackInfo: Codable, Identifiable, Equatable {
    let id: String
    let version: Int
    let file: String
    let bytes: Int
    let sha256: String
    var count: Int? = nil
    /// "cuisine" for an optional cuisine; photo packs leave it empty.
    var kind: String? = nil
    var title: [String: String]? = nil
    var summary: [String: String]? = nil
    var credit: [String: String]? = nil
    var creditURL: String? = nil
    var recipes: Int? = nil

    var isCuisine: Bool { kind == "cuisine" }
    static func localized(_ table: [String: String]?) -> String? {
        table?[L10n.languageCode] ?? table?["en"] ?? table?["ru"]
    }

    var sizeLabel: String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

private struct ContentPackIndex: Codable { let packs: [ContentPackInfo] }

/// Attribution of an openly licensed recipe (CC BY-SA and similar).
struct RecipeSource: Codable, Equatable {
    let title: String
    let url: String
    var lang: String? = nil
    var revision: Int? = nil
    let license: String

    var isValid: Bool { !title.isEmpty && !license.isEmpty && URL(string: url)?.scheme == "https" }
    var link: URL? { URL(string: url) }
}

/// Translations that downloaded cuisines bring for their own dishes.
enum PackStrings {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var tables: [String: [String: String]] = [:]

    static func lookup(_ source: String, language: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return tables[language]?[source]
    }
    static func replace(_ next: [String: [String: String]]) {
        lock.lock(); tables = next; lock.unlock()
    }
}

/// An optional cuisine: a course of its own, its recipes, their translations
/// and photos, all in one pack. It is never selected for menus by itself.
private struct CuisinePackContent: Decodable {
    let course: LadCourse
    let recipes: [PrivateRecipePayload]
    var strings: [String: [String: String]]? = nil
}

enum CuisinePacks {
    /// Courses and recipes of every installed cuisine. Registers their
    /// translations as a side effect.
    static func installed() -> (courses: [LadCourse], recipes: [Recipe]) {
        var courses: [LadCourse] = []
        var recipes: [Recipe] = []
        var strings: [String: [String: String]] = [:]
        for id in ContentPacks.installedIDs().sorted() where id != ContentPacks.coursePhotos {
            guard let url = ContentPacks.fileURL(id), let file = PackFile(url: url),
                  let data = file.file("pack.json"),
                  let pack = try? JSONDecoder().decode(CuisinePackContent.self, from: data), pack.course.id == id else { continue }
            let converted = pack.recipes.compactMap { $0.recipe(privateAccess: false, remoteImage: false) }
            guard !converted.isEmpty, converted.count == pack.recipes.count,
                  Set(pack.course.recipeIDs).isSubset(of: Set(converted.map(\.id))) else { continue }
            courses.append(pack.course)
            recipes += converted
            for (language, table) in pack.strings ?? [:] {
                strings[language, default: [:]].merge(table) { current, _ in current }
            }
        }
        PackStrings.replace(strings)
        return (courses, recipes)
    }
}

/// A pack file mapped into memory; entries are read by name without unpacking.
final class PackFile: @unchecked Sendable {
    private struct Header: Decodable { let files: [String: [Int]] }
    private let data: Data
    private let start: Int
    let entries: [String: (offset: Int, length: Int)]

    init?(url: URL) {
        guard let data = try? Data(contentsOf: url, options: .alwaysMapped), data.count > 8,
              data.prefix(4) == Data("LPK1".utf8) else { return nil }
        let length = data[4..<8].enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
        guard length > 0, data.count >= 8 + length,
              let header = try? JSONDecoder().decode(Header.self, from: data.subdata(in: 8..<(8 + length))) else { return nil }
        var entries: [String: (offset: Int, length: Int)] = [:]
        for (name, span) in header.files {
            guard span.count == 2, span[0] >= 0, span[1] > 0, 8 + length + span[0] + span[1] <= data.count else { return nil }
            entries[name] = (span[0], span[1])
        }
        self.data = data
        self.start = 8 + length
        self.entries = entries
    }

    func file(_ name: String) -> Data? {
        guard let entry = entries[name] else { return nil }
        return data.subdata(in: (start + entry.offset)..<(start + entry.offset + entry.length))
    }
}

/// Dish photos: in the app (starter menu) or in an installed pack.
enum DishPhotos {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()
    private static let lock = NSLock()
    nonisolated(unsafe) private static var opened: [String: PackFile]?

    static func reset() {
        lock.lock(); opened = nil; lock.unlock()
        cache.removeAllObjects()
    }

    private static func packs() -> [PackFile] {
        lock.lock(); defer { lock.unlock() }
        if let opened { return Array(opened.values) }
        var found: [String: PackFile] = [:]
        // Starter dishes and ingredient photos ship inside the app.
        if let url = Bundle.main.url(forResource: "starter-photos", withExtension: "lpk"), let pack = PackFile(url: url) {
            found["starter-photos"] = pack
        }
        for id in ContentPacks.installedIDs() {
            if let url = ContentPacks.fileURL(id), let pack = PackFile(url: url) { found[id] = pack }
        }
        opened = found
        return Array(found.values)
    }

    static func has(_ name: String) -> Bool {
        !name.isEmpty && (UIImage(named: name) != nil || packs().contains { $0.entries[name] != nil })
    }

    /// A photo by its image name; pack photos are decoded at `maxPixels`
    /// (thumbnails stay small in memory).
    static func image(_ name: String, maxPixels: Int = 1080) -> UIImage? {
        guard !name.isEmpty else { return nil }
        if let bundled = UIImage(named: name) { return bundled }
        let key = "\(name)|\(maxPixels)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let data = packs().lazy.compactMap({ $0.file(name) }).first,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels
              ] as CFDictionary) else { return nil }
        let result = UIImage(cgImage: image)
        cache.setObject(result, forKey: key, cost: image.bytesPerRow * image.height)
        return result
    }
}

enum ContentPackError: LocalizedError {
    case unavailable, server, damaged

    var errorDescription: String? {
        switch self {
        case .unavailable: return L10n.text("Пакет пока недоступен. Попробуйте позже.")
        case .server: return L10n.text("Сервер не ответил. Проверьте интернет и попробуйте ещё раз.")
        case .damaged: return L10n.text("Файл скачался с ошибкой. Попробуйте ещё раз.")
        }
    }
}

@MainActor
final class ContentPacks: ObservableObject {
    static let shared = ContentPacks()
    nonisolated static let coursePhotos = "course-photos"
    nonisolated static let indexURL = URL(string: "https://46.225.60.104/ladlekin/packs/index.json")!

    enum Phase: Equatable {
        case idle
        case downloading(Double)
        case failed(String)
    }

    @Published private(set) var phases: [String: Phase] = [:]
    /// Optional cuisines offered by the server and not yet downloaded.
    var offeredCuisines: [ContentPackInfo] {
        available.values.filter { $0.isCuisine && !Self.isInstalled($0.id) }.sorted { $0.id < $1.id }
    }
    @Published private(set) var available: [String: ContentPackInfo] = [:]
    @Published private(set) var revision = 0

    func phase(_ id: String) -> Phase { phases[id] ?? .idle }
    var isBusy: Bool { phases.values.contains { if case .downloading = $0 { return true } else { return false } } }

    // MARK: Files

    nonisolated static var directory: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        return base.appendingPathComponent("Packs", isDirectory: true)
    }
    nonisolated static func fileURL(_ id: String) -> URL? { directory?.appendingPathComponent(id + ".lpk") }
    nonisolated static func infoURL(_ id: String) -> URL? { directory?.appendingPathComponent(id + ".json") }

    #if DEBUG
    /// Unit tests see the full course unless a test asks for the starter one.
    nonisolated(unsafe) static var courseInstalledOverride: Bool? = NSClassFromString("XCTestCase") != nil ? true : nil
    #endif

    nonisolated static func isInstalled(_ id: String) -> Bool {
        #if DEBUG
        if id == coursePhotos, let courseInstalledOverride { return courseInstalledOverride }
        #endif
        guard let file = fileURL(id), let info = infoURL(id) else { return false }
        return FileManager.default.fileExists(atPath: file.path) && FileManager.default.fileExists(atPath: info.path)
    }

    nonisolated static func installedIDs() -> [String] {
        guard let directory, let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return [] }
        return names.filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }.filter(isInstalled)
    }

    nonisolated static func installedInfo(_ id: String) -> ContentPackInfo? {
        guard let url = infoURL(id), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(ContentPackInfo.self, from: data)
    }

    // MARK: Network

    func refreshIndex() async {
        var request = URLRequest(url: Self.indexURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let index = try? JSONDecoder().decode(ContentPackIndex.self, from: data) else { return }
        available = Dictionary(index.packs.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
    }

    /// Downloads, checks and installs a pack. Returns true once it is on disk.
    @discardableResult
    func install(_ id: String) async -> Bool {
        if case .downloading = phase(id) { return false }
        phases[id] = .downloading(0)
        do {
            if available[id] == nil { await refreshIndex() }
            guard let info = available[id], let url = URL(string: info.file, relativeTo: Self.indexURL) else {
                throw ContentPackError.unavailable
            }
            let downloaded = try await download(url, id: id)
            defer { try? FileManager.default.removeItem(at: downloaded) }
            guard (try? downloaded.resourceValues(forKeys: [.fileSizeKey]).fileSize) == info.bytes,
                  try Self.sha256(of: downloaded) == info.sha256.lowercased(),
                  let pack = PackFile(url: downloaded), info.count == nil || pack.entries.count == info.count else {
                throw ContentPackError.damaged
            }
            try Self.place(downloaded, info: info)
            DishPhotos.reset()
            phases[id] = .idle
            revision += 1
            return true
        } catch {
            phases[id] = .failed((error as? LocalizedError)?.errorDescription ?? ContentPackError.server.localizedDescription)
            return false
        }
    }

    func remove(_ id: String) {
        if let file = Self.fileURL(id) { try? FileManager.default.removeItem(at: file) }
        if let info = Self.infoURL(id) { try? FileManager.default.removeItem(at: info) }
        DishPhotos.reset()
        phases[id] = .idle
        revision += 1
    }

    private func download(_ url: URL, id: String) async throws -> URL {
        var observation: NSKeyValueObservation?
        defer { observation?.invalidate() }
        return try await withCheckedThrowingContinuation { continuation in
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
            let task = URLSession.shared.downloadTask(with: request) { location, response, error in
                if error != nil { continuation.resume(throwing: ContentPackError.server); return }
                guard let location, (response as? HTTPURLResponse)?.statusCode == 200 else {
                    continuation.resume(throwing: ContentPackError.server); return
                }
                let kept = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".lpk")
                do {
                    try FileManager.default.moveItem(at: location, to: kept)
                    continuation.resume(returning: kept)
                } catch {
                    continuation.resume(throwing: ContentPackError.damaged)
                }
            }
            var shown = -1
            observation = task.progress.observe(\.fractionCompleted) { progress, _ in
                let percent = Int(progress.fractionCompleted * 100)
                guard percent != shown else { return }
                shown = percent
                Task { @MainActor in
                    if case .downloading = ContentPacks.shared.phase(id) { ContentPacks.shared.phases[id] = .downloading(Double(percent) / 100) }
                }
            }
            task.resume()
        }
    }

    nonisolated private static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    nonisolated private static func place(_ downloaded: URL, info: ContentPackInfo) throws {
        guard var directory, let file = fileURL(info.id), let infoFile = infoURL(info.id) else { throw ContentPackError.damaged }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Packs can be downloaded again at any time: keep them out of iCloud backups.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
        try? FileManager.default.removeItem(at: infoFile)
        if FileManager.default.fileExists(atPath: file.path) {
            _ = try FileManager.default.replaceItemAt(file, withItemAt: downloaded)
        } else {
            try FileManager.default.moveItem(at: downloaded, to: file)
        }
        try JSONEncoder().encode(info).write(to: infoFile, options: .atomic)
    }
}

extension LadStore {
    func installPack(_ id: String) async {
        if await ContentPacks.shared.install(id) { await refreshCourseCatalog() }
    }

    func removePack(_ id: String) async {
        ContentPacks.shared.remove(id)
        await refreshCourseCatalog()
    }

    /// Menus planned before photos became a download keep their pictures: the
    /// pack is fetched for them as soon as the app starts.
    func installCoursePhotosIfNeeded() async {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "--install-pack"), args.indices.contains(index + 1) {
            await installPack(args[index + 1])
            return
        }
        if ProcessInfo.processInfo.arguments.contains("--install-course-pack") {
            await installPack(ContentPacks.coursePhotos)
            return
        }
        if ProcessInfo.processInfo.arguments.contains("--screenshots") { return }
        #endif
        guard !ContentPacks.isInstalled(ContentPacks.coursePhotos) else { return }
        let locked = Set(courses.flatMap { $0.lockedRecipeIDs ?? [] })
        guard !locked.isEmpty, state.slots.contains(where: { $0.allRecipeIDs.contains(where: locked.contains) }) else { return }
        await installPack(ContentPacks.coursePhotos)
    }
}
