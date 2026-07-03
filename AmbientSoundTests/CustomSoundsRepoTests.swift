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
        sourceFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("my-rain-\(UUID().uuidString).mp3")
        try Data("fake mp3".utf8).write(to: sourceFile)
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
