import XCTest
@testable import TubeStreamCore
import TubeStreamWebScript

final class ModelsAndStoresTests: XCTestCase {
    func testVideoBookmarkFormattingAndJumpURL() {
        let bm = VideoBookmark(
            title: "Demo",
            urlString: "https://www.youtube.com/watch?v=abc&t=5s",
            timestampSeconds: 3665,
            note: "Solo",
            tabRawValue: 0
        )
        XCTAssertEqual(bm.formattedTime, "1:01:05")
        XCTAssertEqual(bm.jumpURL?.absoluteString, "https://www.youtube.com/watch?v=abc&t=3665s")
    }

    @MainActor
    func testAppSettingsClampingAndPersistence() {
        let suiteName = "com.nisha.tubestream.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        XCTAssertTrue(settings.adSkipEnabled)
        XCTAssertEqual(settings.volumeBoost, 1.0)

        settings.volumeBoost = 10.0
        XCTAssertEqual(settings.volumeBoost, 3.0)
        settings.playbackRate = 0.01
        XCTAssertEqual(settings.playbackRate, 0.25)
        settings.eqPreset = .vocalClarity
        XCTAssertEqual(settings.eqPreset, .vocalClarity)
    }

    @MainActor
    func testBookmarkStoreAddAndRemove() {
        let suiteName = "com.nisha.tubestream.bmtests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = BookmarkStore(defaults: defaults, key: "bm")
        store.add(title: "Test", urlString: "https://youtu.be/abc", seconds: 90, note: "Chorus", tab: .youtube)
        XCTAssertEqual(store.bookmarks.count, 1)
        XCTAssertEqual(store.bookmarks.first?.formattedTime, "01:30")

        if let id = store.bookmarks.first?.id {
            store.remove(id: id)
        }
        XCTAssertTrue(store.bookmarks.isEmpty)
    }

    func testSharedWebScriptLoads() {
        let script = TubeStreamWebScript.makeUserScript(tabRawValue: 1)
        XCTAssertTrue(script.contains("window.__tubeStreamTab = 1;"))
        XCTAssertTrue(script.contains("__tubeStreamApplyConfig"))
        XCTAssertTrue(script.contains("__tsCaptureSnapshotDataURL"))
        XCTAssertTrue(script.contains("__tsSetLoopA"))
    }
}
