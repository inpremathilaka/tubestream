import XCTest
@testable import TubeStreamCore

final class YtdlpOutputParserTests: XCTestCase {
    func testParseDestination() {
        let ev = YtdlpOutputParser.parse(line: "[download] Destination: /Users/me/Downloads/TubeStream/My Video.mp4")
        XCTAssertEqual(ev, .destination(path: "/Users/me/Downloads/TubeStream/My Video.mp4", title: "My Video"))
    }

    func testParseMerger() {
        let ev = YtdlpOutputParser.parse(line: "[Merger] Merging formats into \"/tmp/Track Name.mp4\"")
        XCTAssertEqual(ev, .merging(path: "/tmp/Track Name.mp4", title: "Track Name"))
    }

    func testParseExtractAudio() {
        let ev = YtdlpOutputParser.parse(line: "[ExtractAudio] Destination: /tmp/Song.mp3")
        XCTAssertEqual(ev, .extractingAudio(path: "/tmp/Song.mp3", title: "Song"))
    }

    func testParseProgress() {
        let ev = YtdlpOutputParser.parse(line: "[download]  42.5% of   58.24MiB at    4.12MiB/s ETA 00:08")
        XCTAssertEqual(ev, .progress(percent: 42.5, detail: "42.5% of   58.24MiB at    4.12MiB/s ETA 00:08"))
    }

    func testIgnoresUnrelatedLine() {
        XCTAssertNil(YtdlpOutputParser.parse(line: "[youtube] Extracting URL: https://www.youtube.com/watch?v=abc"))
    }
}
