import XCTest
@testable import TubeStreamCore

final class URLValidatorTests: XCTestCase {
    func testYouTubeURLs() {
        XCTAssertTrue(URLValidator.isYouTubeURL(URL(string: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")!))
        XCTAssertTrue(URLValidator.isYouTubeURL(URL(string: "https://youtu.be/abc")!))
        XCTAssertTrue(URLValidator.isYouTubeURL(URL(string: "https://music.youtube.com/watch?v=1")!))
        XCTAssertTrue(URLValidator.isYouTubeURL(URL(string: "https://youtube.com./watch?v=1")!))

        XCTAssertFalse(URLValidator.isYouTubeURL(URL(string: "https://youtube.com.evil.com/watch?v=1")!))
        XCTAssertFalse(URLValidator.isYouTubeURL(URL(string: "https://evil-youtube.com/")!))
        XCTAssertFalse(URLValidator.isYouTubeURL(URL(string: "file:///etc/passwd")!))
        XCTAssertFalse(URLValidator.isYouTubeURL(URL(string: "--exec=id")!))
    }

    func testYouTubeMusicURLs() {
        XCTAssertTrue(URLValidator.isYouTubeMusicURL(URL(string: "https://music.youtube.com/watch?v=1")!))
        XCTAssertFalse(URLValidator.isYouTubeMusicURL(URL(string: "https://www.youtube.com/watch?v=1")!))
        XCTAssertFalse(URLValidator.isYouTubeMusicURL(URL(string: "https://music.youtube.com.evil.com/")!))
    }

    func testInAppAndExternalURLs() {
        XCTAssertTrue(URLValidator.isAllowedInAppNavigationURL(URL(string: "https://accounts.google.com/signin")!))
        XCTAssertTrue(URLValidator.isAllowedInAppNavigationURL(URL(string: "about:blank")!))
        XCTAssertFalse(URLValidator.isAllowedInAppNavigationURL(URL(string: "https://evil-google.com")!))
        XCTAssertFalse(URLValidator.isAllowedInAppNavigationURL(URL(string: "https://youtube.com.attacker.com")!))

        XCTAssertTrue(URLValidator.isSafeExternalURL(URL(string: "https://example.com")!))
        XCTAssertTrue(URLValidator.isSafeExternalURL(URL(string: "http://example.com")!))
        XCTAssertFalse(URLValidator.isSafeExternalURL(URL(string: "file:///etc/passwd")!))
        XCTAssertFalse(URLValidator.isSafeExternalURL(URL(string: "javascript:alert(1)")!))
    }

    func testArtworkAndGitHubURLs() {
        XCTAssertTrue(URLValidator.isTrustedArtworkURL(URL(string: "https://i.ytimg.com/vi/abc/hqdefault.jpg")!))
        XCTAssertTrue(URLValidator.isTrustedArtworkURL(URL(string: "https://lh3.googleusercontent.com/abc")!))
        XCTAssertFalse(URLValidator.isTrustedArtworkURL(URL(string: "http://i.ytimg.com/vi/abc/hqdefault.jpg")!))
        XCTAssertFalse(URLValidator.isTrustedArtworkURL(URL(string: "http://127.0.0.1/art.png")!))

        XCTAssertTrue(URLValidator.isTrustedGitHubAPIURL(URL(string: "https://api.github.com/repos/a/b/releases/latest")!))
        XCTAssertFalse(URLValidator.isTrustedGitHubAPIURL(URL(string: "https://api.github.com.evil.com/repos")!))
        XCTAssertTrue(URLValidator.isTrustedGitHubReleaseURL(URL(string: "https://objects.githubusercontent.com/abc/app.pkg")!))
        XCTAssertFalse(URLValidator.isTrustedGitHubReleaseURL(URL(string: "https://github.com.evil.com/app.pkg")!))
    }
}
