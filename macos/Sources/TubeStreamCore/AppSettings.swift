import Foundation

@MainActor
public final class AppSettings {
    public static let shared = AppSettings()
    private let defaults: UserDefaults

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
        static let eqPreset = "TubeStreamEQPreset"
        static let volumeBoost = "TubeStreamVolumeBoost"
        static let audioOnly = "TubeStreamAudioOnlyMode"
        static let dynamicTint = "TubeStreamDynamicTint"
        static let customCSS = "TubeStreamCustomCSS"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var lastTab: ServiceTab {
        get { ServiceTab(rawValue: defaults.integer(forKey: Keys.lastTab)) ?? .youtube }
        set { defaults.set(newValue.rawValue, forKey: Keys.lastTab) }
    }

    public var adSkipEnabled: Bool {
        get { defaults.object(forKey: Keys.adSkip) == nil ? true : defaults.bool(forKey: Keys.adSkip) }
        set { defaults.set(newValue, forKey: Keys.adSkip) }
    }

    public var hideShortsEnabled: Bool {
        get { defaults.bool(forKey: Keys.hideShorts) }
        set { defaults.set(newValue, forKey: Keys.hideShorts) }
    }

    public var autoPauseOtherEnabled: Bool {
        get { defaults.object(forKey: Keys.autoPauseOther) == nil ? true : defaults.bool(forKey: Keys.autoPauseOther) }
        set { defaults.set(newValue, forKey: Keys.autoPauseOther) }
    }

    public var preferredQuality: VideoQuality {
        get {
            guard let raw = defaults.string(forKey: Keys.quality),
                  let q = VideoQuality(rawValue: raw) else { return .auto }
            return q
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.quality) }
    }

    public var playbackRate: Double {
        get {
            let v = defaults.double(forKey: Keys.playbackRate)
            return v >= 0.25 && v <= 4.0 ? v : 1.0
        }
        set { defaults.set(max(0.25, min(4.0, newValue)), forKey: Keys.playbackRate) }
    }

    public var uiTheme: UITheme {
        get {
            guard let raw = defaults.string(forKey: Keys.uiTheme),
                  let t = UITheme(rawValue: raw) else { return .defaultDark }
            return t
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.uiTheme) }
    }

    public var focusModeEnabled: Bool {
        get { defaults.bool(forKey: Keys.focusMode) }
        set { defaults.set(newValue, forKey: Keys.focusMode) }
    }

    public var hideCommentsEnabled: Bool {
        get { defaults.bool(forKey: Keys.hideComments) }
        set { defaults.set(newValue, forKey: Keys.hideComments) }
    }

    public var hideSidebarEnabled: Bool {
        get { defaults.bool(forKey: Keys.hideSidebar) }
        set { defaults.set(newValue, forKey: Keys.hideSidebar) }
    }

    public var cleanUIEnabled: Bool {
        get { defaults.bool(forKey: Keys.cleanUI) }
        set { defaults.set(newValue, forKey: Keys.cleanUI) }
    }

    public var eqPreset: EQPreset {
        get {
            guard let raw = defaults.string(forKey: Keys.eqPreset),
                  let p = EQPreset(rawValue: raw) else { return .flat }
            return p
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.eqPreset) }
    }

    public var volumeBoost: Double {
        get {
            let v = defaults.double(forKey: Keys.volumeBoost)
            return v >= 1.0 && v <= 3.0 ? v : 1.0
        }
        set { defaults.set(max(1.0, min(3.0, newValue)), forKey: Keys.volumeBoost) }
    }

    public var audioOnlyEnabled: Bool {
        get { defaults.bool(forKey: Keys.audioOnly) }
        set { defaults.set(newValue, forKey: Keys.audioOnly) }
    }

    public var dynamicTintEnabled: Bool {
        get { defaults.bool(forKey: Keys.dynamicTint) }
        set { defaults.set(newValue, forKey: Keys.dynamicTint) }
    }

    public var customCSS: String {
        get { defaults.string(forKey: Keys.customCSS) ?? "" }
        set { defaults.set(newValue, forKey: Keys.customCSS) }
    }
}
