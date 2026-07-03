import XCTest
@testable import AmbientSound

@MainActor
final class AudioStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var store: AudioStore!

    override func setUp() {
        super.setUp()
        // A path-like suite name (#file) is invalid and silently falls back to
        // the app's standard defaults — that polluted real user data once.
        suiteName = "tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        store = AudioStore(recentsRepo: RecentsRepo(defaults: defaults))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testToggleSoundStartsAndStopsTrack() {
        store.toggleSound("white")
        XCTAssertTrue(store.isPlaying("white"))
        XCTAssertEqual(store.tracks["white"]?.volume, AudioEngine.defaultVolume)

        store.toggleSound("white")
        XCTAssertFalse(store.isPlaying("white"))
        XCTAssertTrue(store.tracks.isEmpty)
    }

    func testToggleUnknownSoundIsIgnored() {
        store.toggleSound("does-not-exist")
        XCTAssertTrue(store.tracks.isEmpty)
    }

    func testPlayingRecordsARecent() {
        // Recents drive the 我的 page; playback without history is a bug.
        store.toggleSound("white")
        let recents = RecentsRepo(defaults: defaults).listRecent()
        XCTAssertEqual(recents.first?.refId, "white")
        XCTAssertEqual(recents.first?.type, .sound)
    }

    func testStoppingDoesNotRecordARecent() {
        store.toggleSound("white")
        store.toggleSound("white")
        XCTAssertEqual(RecentsRepo(defaults: defaults).listRecent().count, 1)
    }

    func testSetVolumeUpdatesTrackState() {
        store.toggleSound("white")
        store.setVolume("white", 0.2)
        XCTAssertEqual(store.tracks["white"]?.volume, 0.2)
    }

    func testSetVolumeOnStoppedSoundIsIgnored() {
        store.setVolume("white", 0.2)
        XCTAssertNil(store.tracks["white"])
    }

    func testStopAllClearsEverything() {
        store.toggleSound("white")
        store.toggleSound("rain")
        store.stopAll()
        XCTAssertTrue(store.tracks.isEmpty)
    }
}
