import Foundation

public enum URLValidator {
    public static let youtubeDomains = ["youtube.com", "youtu.be"]
    public static let inAppAllowedDomains = [
        "youtube.com",
        "youtu.be",
        "google.com",
        "gstatic.com",
        "googleapis.com",
        "googleusercontent.com"
    ]
    public static let trustedArtworkDomains = [
        "ytimg.com",
        "ggpht.com",
        "googleusercontent.com",
        "youtube.com",
        "gstatic.com"
    ]

    private static func normalizedHost(_ host: String) -> String {
        var h = host.lowercased()
        while h.hasSuffix(".") {
            h.removeLast()
        }
        return h
    }

    public static func hostMatches(_ host: String, allowedDomains: [String]) -> Bool {
        let h = normalizedHost(host)
        guard !h.isEmpty else { return false }
        return allowedDomains.contains { h == $0 || h.hasSuffix(".\($0)") }
    }

    private static func isBlockedMusicHost(_ host: String) -> Bool {
        normalizedHost(host) == "music.youtube.com"
    }

    public static func isHTTPOrHTTPS(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "https" || scheme == "http"
    }

    public static func isHTTPS(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
    }

    public static func isSafeExternalURL(_ url: URL) -> Bool {
        isHTTPOrHTTPS(url)
    }

    public static func isYouTubeURL(_ url: URL) -> Bool {
        guard isHTTPOrHTTPS(url), let host = url.host, !isBlockedMusicHost(host) else { return false }
        return hostMatches(host, allowedDomains: youtubeDomains)
    }

    public static func isYouTubeOriginHost(_ host: String) -> Bool {
        guard !isBlockedMusicHost(host) else { return false }
        return hostMatches(host, allowedDomains: youtubeDomains)
    }

    public static func isAllowedInAppNavigationURL(_ url: URL) -> Bool {
        if url.absoluteString.lowercased() == "about:blank" {
            return true
        }
        guard isHTTPOrHTTPS(url), let host = url.host, !isBlockedMusicHost(host) else { return false }
        return hostMatches(host, allowedDomains: inAppAllowedDomains)
    }

    public static func isTrustedArtworkURL(_ url: URL) -> Bool {
        guard isHTTPS(url), let host = url.host else { return false }
        return hostMatches(host, allowedDomains: trustedArtworkDomains)
    }

    public static func isTrustedGitHubAPIURL(_ url: URL) -> Bool {
        guard isHTTPS(url), let host = url.host else { return false }
        return hostMatches(host, allowedDomains: ["api.github.com"])
    }

    public static func isTrustedGitHubReleaseURL(_ url: URL) -> Bool {
        guard isHTTPS(url), let host = url.host else { return false }
        return hostMatches(host, allowedDomains: ["github.com", "githubusercontent.com"])
    }
}
