import Foundation

enum ServiceTab: Int {
    case youtube = 0
    case youtubeMusic = 1

    var title: String {
        switch self {
        case .youtube: return "YouTube"
        case .youtubeMusic: return "YouTube Music"
        }
    }

    var homeURL: URL {
        switch self {
        case .youtube: return URL(string: "https://www.youtube.com")!
        case .youtubeMusic: return URL(string: "https://music.youtube.com")!
        }
    }
}

enum VideoQuality: String, CaseIterable {
    case auto = "auto"
    case q2160 = "highres"
    case q1440 = "hd1440"
    case q1080 = "hd1080"
    case q720 = "hd720"

    var label: String {
        switch self {
        case .auto: return "Auto"
        case .q2160: return "4K (2160p)"
        case .q1440: return "1440p"
        case .q1080: return "1080p"
        case .q720: return "720p"
        }
    }
}

enum UITheme: String, CaseIterable {
    case defaultDark = "default"
    case oledBlack = "oled"
    case midnightGlass = "midnight"
    case cinemaCrimson = "crimson"

    var label: String {
        switch self {
        case .defaultDark: return "Default Dark"
        case .oledBlack: return "True OLED Black"
        case .midnightGlass: return "Midnight Glass"
        case .cinemaCrimson: return "Cinema Crimson"
        }
    }
}

let kSafariUserAgent =
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15"
let kGitHubRepo = "YOUR_GITHUB_USERNAME/tubestream"

@MainActor
final class AppSettings {
    static let shared = AppSettings()
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let lastTab = "TubeStreamLastTab"
        static let adSkip = "TubeStreamAdSkipEnabled"
        static let hideShorts = "TubeStreamHideShortsEnabled"
        static let autoPauseOther = "TubeStreamAutoPauseOtherEnabled"
        static let quality = "TubeStreamPreferredQuality"
        static let playbackRate = "TubeStreamPlaybackRate"
        static let uiTheme = "TubeStreamUITheme"
        static let focusMode = "TubeStreamFocusMode"
        static let hideComments = "TubeStreamHideComments"
        static let hideSidebar = "TubeStreamHideSidebar"
        static let cleanUI = "TubeStreamCleanUI"
    }

    var lastTab: ServiceTab {
        get { ServiceTab(rawValue: defaults.integer(forKey: Keys.lastTab)) ?? .youtube }
        set { defaults.set(newValue.rawValue, forKey: Keys.lastTab) }
    }

    var adSkipEnabled: Bool {
        get { defaults.object(forKey: Keys.adSkip) == nil ? true : defaults.bool(forKey: Keys.adSkip) }
        set { defaults.set(newValue, forKey: Keys.adSkip) }
    }

    var hideShortsEnabled: Bool {
        get { defaults.object(forKey: Keys.hideShorts) == nil ? false : defaults.bool(forKey: Keys.hideShorts) }
        set { defaults.set(newValue, forKey: Keys.hideShorts) }
    }

    var autoPauseOtherEnabled: Bool {
        get { defaults.object(forKey: Keys.autoPauseOther) == nil ? true : defaults.bool(forKey: Keys.autoPauseOther) }
        set { defaults.set(newValue, forKey: Keys.autoPauseOther) }
    }

    var preferredQuality: VideoQuality {
        get {
            guard let raw = defaults.string(forKey: Keys.quality),
                  let q = VideoQuality(rawValue: raw) else { return .auto }
            return q
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.quality) }
    }

    var playbackRate: Double {
        get {
            let v = defaults.double(forKey: Keys.playbackRate)
            return v >= 0.25 && v <= 4.0 ? v : 1.0
        }
        set { defaults.set(newValue, forKey: Keys.playbackRate) }
    }

    var uiTheme: UITheme {
        get {
            guard let raw = defaults.string(forKey: Keys.uiTheme),
                  let t = UITheme(rawValue: raw) else { return .defaultDark }
            return t
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.uiTheme) }
    }

    var focusModeEnabled: Bool {
        get { defaults.bool(forKey: Keys.focusMode) }
        set { defaults.set(newValue, forKey: Keys.focusMode) }
    }

    var hideCommentsEnabled: Bool {
        get { defaults.bool(forKey: Keys.hideComments) }
        set { defaults.set(newValue, forKey: Keys.hideComments) }
    }

    var hideSidebarEnabled: Bool {
        get { defaults.bool(forKey: Keys.hideSidebar) }
        set { defaults.set(newValue, forKey: Keys.hideSidebar) }
    }

    var cleanUIEnabled: Bool {
        get { defaults.bool(forKey: Keys.cleanUI) }
        set { defaults.set(newValue, forKey: Keys.cleanUI) }
    }
}
