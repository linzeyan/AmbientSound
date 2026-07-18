import AVFoundation
import Foundation

/// Resolves the app's iCloud Drive container once. `url(forUbiquityContainer
/// Identifier:)` can block on first call, so warmUp() runs it off-main at
/// launch; nil means no iCloud account (or capability missing).
enum UbiquityContainer {
    private static let lock = NSLock()
    private static var cached: URL??

    static var soundsDirectory: URL? {
        lock.lock()
        defer { lock.unlock() }
        if let cached { return cached }
        let url = FileManager.default.url(forUbiquityContainerIdentifier: nil)?
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent("UserSounds", isDirectory: true)
        cached = url
        return url
    }

    static func warmUp() {
        DispatchQueue.global(qos: .utility).async { _ = soundsDirectory }
    }
}

/// User-imported sounds. Card metadata (name + glyph) lives in UserDefaults —
/// small JSON, mirrored across devices by CloudSync when iCloud sync is on.
/// The audio files themselves don't fit the KVS quota, so they live in the
/// iCloud Drive app container while sync is enabled (the system transfers
/// them) and in local Application Support otherwise; toggling sync moves them.
final class CustomSoundsRepo {
    static let storageKey = "customSounds.v1"
    static let maxNameLength = 50
    /// Generous for looping ambience (hours of AAC); mainly guards against
    /// filling the container / iCloud quota with one accidental pick.
    static let defaultMaxFileBytes = 100 * 1024 * 1024

    enum ImportError: LocalizedError {
        case tooLarge(limitMB: Int)
        case unreadableAudio

        var errorDescription: String? {
            switch self {
            case .tooLarge(let limitMB):
                return "音檔過大（上限 %d MB）".localized(limitMB)
            case .unreadableAudio:
                return "檔案不是可播放的音檔".localized
            }
        }
    }

    private let defaults: UserDefaults
    private let localDir: URL
    private let cloudDir: URL?
    private let syncEnabled: () -> Bool
    private let maxFileBytes: Int

    init(defaults: UserDefaults = .standard,
         localDirectory: URL? = nil,
         cloudDirectory: URL? = UbiquityContainer.soundsDirectory,
         syncEnabled: (() -> Bool)? = nil,
         maxFileBytes: Int = CustomSoundsRepo.defaultMaxFileBytes) {
        self.defaults = defaults
        self.maxFileBytes = maxFileBytes
        self.localDir = localDirectory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("UserSounds", isDirectory: true)
        self.cloudDir = cloudDirectory
        self.syncEnabled = syncEnabled ?? { SettingsRepo(defaults: defaults).load().iCloudSyncEnabled }
    }

    /// Oldest first, so cards keep a stable position on the grid.
    /// Metadata can arrive via cloud sync, i.e. it is external input: an
    /// entry whose fileName could escape the sounds directory ("../…") is
    /// dropped here, the single choke point every other method goes through.
    func listAll() -> [CustomSound] {
        (defaults.loadJSON([CustomSound].self, forKey: CustomSoundsRepo.storageKey) ?? [])
            .filter { Self.isSafeFileName($0.fileName) }
            .sorted { $0.createdAt < $1.createdAt }
    }

    func byId(_ id: String) -> CustomSound? {
        listAll().first { $0.id == id }
    }

    func soundDef(id: String) -> SoundDef? {
        byId(id).map(soundDef(for:))
    }

    func soundDef(for sound: CustomSound) -> SoundDef {
        SoundDef(id: sound.id, name: sound.name, type: .file, fileName: nil,
                 glyph: sound.glyph, fileURL: fileURL(for: sound))
    }

    /// Copies the picked file into the active container and registers it.
    /// Files-app URLs are security-scoped, so access is bracketed.
    /// The copy is only kept if AVAudioFile can actually read it — the
    /// picker's UTType filter trusts the extension, not the content.
    func importSound(from url: URL) throws -> CustomSound {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
           size > maxFileBytes {
            throw ImportError.tooLarge(limitMB: maxFileBytes / (1024 * 1024))
        }

        let directory = activeDir
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let fileName = "\(id).\(Self.sanitizedExtension(url.pathExtension))"
        let destination = directory.appendingPathComponent(fileName)
        try FileManager.default.copyItem(at: url, to: destination)

        guard (try? AVAudioFile(forReading: destination)) != nil else {
            try? FileManager.default.removeItem(at: destination)
            throw ImportError.unreadableAudio
        }

        let baseName = url.deletingPathExtension().lastPathComponent
        let sound = CustomSound(
            id: id,
            name: String(baseName.prefix(Self.maxNameLength)),
            glyph: String(baseName.prefix(1)),
            fileName: fileName,
            createdAt: Date()
        )
        var all = listAll()
        all.append(sound)
        defaults.saveJSON(all, forKey: CustomSoundsRepo.storageKey)
        return sound
    }

    func update(_ sound: CustomSound) {
        var all = listAll()
        guard let index = all.firstIndex(where: { $0.id == sound.id }) else { return }
        var updated = sound
        updated.name = String(sound.name.prefix(Self.maxNameLength))
        updated.glyph = String(sound.glyph.prefix(1))
        all[index] = updated
        defaults.saveJSON(all, forKey: CustomSoundsRepo.storageKey)
    }

    func delete(id: String) {
        var all = listAll()
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        let fileName = all[index].fileName
        for dir in [localDir, cloudDir].compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(fileName))
        }
        all.remove(at: index)
        defaults.saveJSON(all, forKey: CustomSoundsRepo.storageKey)
    }

    /// The playable URL: prefers the active container, falls back to the
    /// other one (covers a toggle whose file move failed).
    func fileURL(for sound: CustomSound) -> URL {
        let active = activeDir.appendingPathComponent(sound.fileName)
        if FileManager.default.fileExists(atPath: active.path) {
            return active
        }
        let fallback = (syncEnabled() ? localDir : cloudDir)?.appendingPathComponent(sound.fileName)
        if let fallback, FileManager.default.fileExists(atPath: fallback.path) {
            return fallback
        }
        return active
    }

    /// Moves the audio files between local storage and the iCloud container
    /// when the sync setting flips. setUbiquitous does the actual transfer.
    func migrateFiles(toCloud: Bool) {
        guard let cloudDir else { return }
        let (from, to) = toCloud ? (localDir, cloudDir) : (cloudDir, localDir)
        try? FileManager.default.createDirectory(at: to, withIntermediateDirectories: true)
        for sound in listAll() {
            let source = from.appendingPathComponent(sound.fileName)
            let destination = to.appendingPathComponent(sound.fileName)
            guard FileManager.default.fileExists(atPath: source.path),
                  !FileManager.default.fileExists(atPath: destination.path) else { continue }
            try? FileManager.default.setUbiquitous(toCloud, itemAt: source, destinationURL: destination)
        }
    }

    /// Asks iCloud to materialize files another device uploaded (they start
    /// as placeholders). Fire-and-forget; playing before the download lands
    /// surfaces the normal load-error toast.
    func kickDownloads() {
        guard syncEnabled(), let cloudDir else { return }
        for sound in listAll() {
            let url = cloudDir.appendingPathComponent(sound.fileName)
            if !FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            }
        }
    }

    private var activeDir: URL {
        syncEnabled() ? (cloudDir ?? localDir) : localDir
    }

    /// True only for plain "name.ext"-style names that stay inside the
    /// sounds directory when appended to it.
    private static func isSafeFileName(_ name: String) -> Bool {
        !name.isEmpty
            && !name.hasPrefix(".")
            && !name.contains("..")
            && name.rangeOfCharacter(from: CharacterSet(charactersIn: "/\\")) == nil
    }

    /// Keeps generated file names shell- and path-safe regardless of what
    /// the picked file's extension contains.
    private static func sanitizedExtension(_ ext: String) -> String {
        let cleaned = String(ext.lowercased().unicodeScalars
            .filter { CharacterSet.alphanumerics.contains($0) }
            .map(Character.init))
        return cleaned.isEmpty ? "mp3" : String(cleaned.prefix(8))
    }
}
