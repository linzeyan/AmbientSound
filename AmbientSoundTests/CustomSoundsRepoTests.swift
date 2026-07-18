import AVFoundation
import XCTest
@testable import AmbientSound

final class CustomSoundsRepoTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var localDir: URL!
    private var repo: CustomSoundsRepo!
    private var sourceFile: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        localDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("tests-sounds-\(UUID().uuidString)", isDirectory: true)
        repo = CustomSoundsRepo(
            defaults: defaults,
            localDirectory: localDir,
            cloudDirectory: nil,
            syncEnabled: { false }
        )
        // Import validates content with AVAudioFile, so the fixture must be
        // real (if tiny) audio, not just an .mp3-named blob.
        sourceFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("my-rain-\(UUID().uuidString).wav")
        let format = AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1)!
        let file = try AVAudioFile(forWriting: sourceFile, settings: format.settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 800)!
        buffer.frameLength = 800
        try file.write(from: buffer)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: localDir)
        try? FileManager.default.removeItem(at: sourceFile)
        super.tearDown()
    }

    func testImportCopiesFileAndRegistersMetadata() throws {
        let sound = try repo.importSound(from: sourceFile)

        XCTAssertEqual(repo.listAll(), [sound])
        XCTAssertTrue(sound.name.hasPrefix("my-rain"))
        XCTAssertEqual(sound.glyph, "m") // first character of the file name
        XCTAssertTrue(FileManager.default.fileExists(atPath: repo.fileURL(for: sound).path))
        // The original stays where the user picked it from.
        XCTAssertTrue(FileManager.default.fileExists(atPath: sourceFile.path))
    }

    func testUpdateEditsCardMetadata() throws {
        var sound = try repo.importSound(from: sourceFile)
        sound.name = "夜雨"
        sound.glyph = "雨"

        repo.update(sound)

        XCTAssertEqual(repo.byId(sound.id)?.name, "夜雨")
        XCTAssertEqual(repo.byId(sound.id)?.glyph, "雨")
    }

    func testUpdateClampsNameAndGlyphLength() throws {
        var sound = try repo.importSound(from: sourceFile)
        sound.name = String(repeating: "雨", count: 80)
        sound.glyph = "雨聲"

        repo.update(sound)

        XCTAssertEqual(repo.byId(sound.id)?.name.count, CustomSoundsRepo.maxNameLength)
        XCTAssertEqual(repo.byId(sound.id)?.glyph, "雨")
    }

    func testDeleteRemovesMetadataAndFile() throws {
        let sound = try repo.importSound(from: sourceFile)
        let fileURL = repo.fileURL(for: sound)

        repo.delete(id: sound.id)

        XCTAssertTrue(repo.listAll().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path))
    }

    func testSoundDefResolvesImportedSound() throws {
        let sound = try repo.importSound(from: sourceFile)

        let def = repo.soundDef(id: sound.id)

        XCTAssertEqual(def?.id, sound.id)
        XCTAssertEqual(def?.type, .file)
        XCTAssertNotNil(def?.fileURL)
    }

    // MARK: - Security

    func testImportRejectsFileThatIsNotAudio() throws {
        let fake = FileManager.default.temporaryDirectory
            .appendingPathComponent("fake-\(UUID().uuidString).mp3")
        try Data("definitely not audio".utf8).write(to: fake)
        defer { try? FileManager.default.removeItem(at: fake) }

        XCTAssertThrowsError(try repo.importSound(from: fake)) { error in
            guard case CustomSoundsRepo.ImportError.unreadableAudio = error else {
                return XCTFail("expected unreadableAudio, got \(error)")
            }
        }
        XCTAssertTrue(repo.listAll().isEmpty)
        // The rejected copy must not linger in the container.
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: localDir.path)) ?? []
        XCTAssertTrue(leftovers.isEmpty)
    }

    func testImportRejectsOversizeFile() {
        let tinyLimitRepo = CustomSoundsRepo(
            defaults: defaults,
            localDirectory: localDir,
            cloudDirectory: nil,
            syncEnabled: { false },
            maxFileBytes: 4
        )

        XCTAssertThrowsError(try tinyLimitRepo.importSound(from: sourceFile)) { error in
            guard case CustomSoundsRepo.ImportError.tooLarge = error else {
                return XCTFail("expected tooLarge, got \(error)")
            }
        }
        XCTAssertTrue(tinyLimitRepo.listAll().isEmpty)
    }

    func testListAllDropsPathTraversalFileNames() throws {
        // Synced metadata is external input: a crafted fileName must never
        // resolve outside the sounds directory.
        let evil = CustomSound(id: "e", name: "evil", glyph: "e",
                               fileName: "../../Library/Preferences/evil.mp3",
                               createdAt: Date())
        let good = CustomSound(id: "g", name: "good", glyph: "g",
                               fileName: "good.mp3", createdAt: Date())
        defaults.set(try JSONEncoder().encode([evil, good]), forKey: CustomSoundsRepo.storageKey)

        XCTAssertEqual(repo.listAll().map(\.id), ["g"])
    }

    func testImportSanitizesHostileExtension() throws {
        let weird = FileManager.default.temporaryDirectory
            .appendingPathComponent("weird-\(UUID().uuidString).wav#$%")
        try FileManager.default.copyItem(at: sourceFile, to: weird)
        defer { try? FileManager.default.removeItem(at: weird) }

        let sound = try repo.importSound(from: weird)

        XCTAssertTrue(sound.fileName.hasSuffix(".wav"))
    }

    func testMergeCustomSoundsUnionsById() {
        let a = CustomSound(id: "1", name: "a", glyph: "a", fileName: "1.mp3",
                            createdAt: Date(timeIntervalSince1970: 10))
        let aDupe = CustomSound(id: "1", name: "a2", glyph: "a", fileName: "1.mp3",
                                createdAt: Date(timeIntervalSince1970: 10))
        let b = CustomSound(id: "2", name: "b", glyph: "b", fileName: "2.mp3",
                            createdAt: Date(timeIntervalSince1970: 5))

        let merged = CloudSync.mergeCustomSounds([a], [aDupe, b])

        XCTAssertEqual(merged.map(\.id), ["2", "1"]) // oldest first, deduped
    }
}
