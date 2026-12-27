import XCTest
import CryptoKit
@testable import TubeStreamCore

final class UpdateVerifierTests: XCTestCase {
    func testVersionComparison() {
        XCTAssertTrue(UpdateVerifier.isVersion("3.2.0", newerThan: "3.1.0"))
        XCTAssertTrue(UpdateVerifier.isVersion("3.1.1", newerThan: "3.1.0"))
        XCTAssertTrue(UpdateVerifier.isVersion("4.0", newerThan: "3.9.9"))
        XCTAssertFalse(UpdateVerifier.isVersion("3.1.0", newerThan: "3.1.0"))
        XCTAssertFalse(UpdateVerifier.isVersion("3.0.9", newerThan: "3.1.0"))
    }

    func testSHA256AndParsing() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ts_core_test_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let file = dir.appendingPathComponent("sample.bin")
        let payload = Data("TubeStream-Core-Test".utf8)
        try payload.write(to: file)

        let expected = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(try UpdateVerifier.sha256Hex(ofFileAt: file), expected)
        XCTAssertEqual(UpdateVerifier.extractDigestSHA256("sha256:\(expected.uppercased())"), expected)
        XCTAssertNil(UpdateVerifier.extractDigestSHA256("md5:\(expected)"))
        XCTAssertNil(UpdateVerifier.extractDigestSHA256("sha256:bad"))

        let sums = """
        0000000000000000000000000000000000000000000000000000000000000000  other.zip
        \(expected) *./TubeStream-Installer.pkg
        """
        XCTAssertEqual(
            UpdateVerifier.parseExpectedSHA256(from: sums, matchingFilename: "TubeStream-Installer.pkg"),
            expected
        )
        XCTAssertEqual(
            UpdateVerifier.parseExpectedSHA256(from: "\(expected)\n", matchingFilename: "TubeStream-Installer.pkg"),
            expected
        )
        XCTAssertNil(UpdateVerifier.parseExpectedSHA256(from: sums, matchingFilename: "missing.pkg"))
    }

    func testFilenameSanitization() {
        XCTAssertEqual(UpdateVerifier.sanitizeAssetFilename("TubeStream-Installer.pkg"), "TubeStream-Installer.pkg")
        XCTAssertNil(UpdateVerifier.sanitizeAssetFilename("../evil.pkg"))
        XCTAssertNil(UpdateVerifier.sanitizeAssetFilename("dir/app.pkg"))
        XCTAssertNil(UpdateVerifier.sanitizeAssetFilename(".."))
        XCTAssertNil(UpdateVerifier.sanitizeAssetFilename(""))
    }
}
