import Foundation
import CryptoKit

public struct ReleaseAsset: Codable, Sendable {
    public let name: String
    public let browser_download_url: String
    public let digest: String?

    public init(name: String, browser_download_url: String, digest: String? = nil) {
        self.name = name
        self.browser_download_url = browser_download_url
        self.digest = digest
    }
}

public struct ReleaseInfo: Codable, Sendable {
    public let tag_name: String
    public let name: String?
    public let body: String?
    public let html_url: String
    public let assets: [ReleaseAsset]

    public init(tag_name: String, name: String? = nil, body: String? = nil, html_url: String, assets: [ReleaseAsset]) {
        self.tag_name = tag_name
        self.name = name
        self.body = body
        self.html_url = html_url
        self.assets = assets
    }
}

public enum UpdateVerifier {
    public static func isVersion(_ remote: String, newerThan local: String) -> Bool {
        let rParts = remote.split(separator: ".").compactMap { Int($0) }
        let lParts = local.split(separator: ".").compactMap { Int($0) }
        let count = max(rParts.count, lParts.count)
        for i in 0..<count {
            let rv = i < rParts.count ? rParts[i] : 0
            let lv = i < lParts.count ? lParts[i] : 0
            if rv != lv { return rv > lv }
        }
        return false
    }

    public static func sha256Hex(ofFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 65_536) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func isHexSHA256(_ value: String) -> Bool {
        guard value.count == 64 else { return false }
        return value.unicodeScalars.allSatisfy { s in
            (s.value >= 48 && s.value <= 57) || // 0-9
            (s.value >= 65 && s.value <= 70) || // A-F
            (s.value >= 97 && s.value <= 102)   // a-f
        }
    }

    public static func extractDigestSHA256(_ digest: String?) -> String? {
        guard let raw = digest?.trimmingCharacters(in: .whitespacesAndNewlines),
              raw.lowercased().hasPrefix("sha256:") else { return nil }
        let hex = String(raw.dropFirst("sha256:".count))
        return isHexSHA256(hex) ? hex.lowercased() : nil
    }

    public static func parseExpectedSHA256(from text: String, matchingFilename filename: String) -> String? {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return nil }

        let targetLower = filename.lowercased()
        for line in lines {
            let parts = line.split(whereSeparator: { $0.isWhitespace })
            guard let first = parts.first else { continue }
            let hash = String(first)
            guard isHexSHA256(hash) else { continue }
            if parts.count >= 2 {
                var nameToken = String(parts[1])
                if nameToken.hasPrefix("*") {
                    nameToken.removeFirst()
                }
                let candidate = URL(fileURLWithPath: nameToken).lastPathComponent.lowercased()
                if candidate == targetLower {
                    return hash.lowercased()
                }
            } else if lines.count == 1 {
                return hash.lowercased()
            }
        }
        return nil
    }

    public static func sanitizeAssetFilename(_ name: String) -> String? {
        let candidate = URL(fileURLWithPath: name).lastPathComponent
        guard !candidate.isEmpty,
              candidate != ".",
              candidate != "..",
              candidate == name else {
            return nil
        }
        return candidate
    }
}
