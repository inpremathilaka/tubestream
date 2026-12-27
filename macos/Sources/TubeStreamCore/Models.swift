import Foundation

public let kSafariUserAgent =
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15"

public enum ServiceTab: Int, Sendable {
    case youtube = 0
    case youtubeMusic = 1

    public var title: String {
        switch self {
        case .youtube: return "YouTube"
        case .youtubeMusic: return "YouTube Music"
        }
    }

    public var homeURL: URL {
        switch self {
        case .youtube: return URL(string: "https://www.youtube.com")!
        case .youtubeMusic: return URL(string: "https://music.youtube.com")!
        }
    }
}

public enum VideoQuality: String, CaseIterable, Sendable {
    case auto = "auto"
    case q2160 = "highres"
    case q1440 = "hd1440"
    case q1080 = "hd1080"
    case q720 = "hd720"

    public var label: String {
        switch self {
        case .auto: return "Auto"
        case .q2160: return "4K (2160p)"
        case .q1440: return "1440p"
        case .q1080: return "1080p"
        case .q720: return "720p"
        }
    }
}

public enum UITheme: String, CaseIterable, Sendable {
    case defaultDark = "default"
    case oledBlack = "oled"
    case midnightGlass = "midnight"
    case cinemaCrimson = "crimson"

    public var label: String {
        switch self {
        case .defaultDark: return "Default Dark"
        case .oledBlack: return "True OLED Black"
        case .midnightGlass: return "Midnight Glass"
        case .cinemaCrimson: return "Cinema Crimson"
        }
    }
}

public enum EQPreset: String, CaseIterable, Sendable {
    case flat = "flat"
    case bassBoost = "bass"
    case vocalClarity = "vocal"
    case acoustic = "acoustic"
    case lateNight = "night"

    public var label: String {
        switch self {
        case .flat: return "Flat (Default)"
        case .bassBoost: return "Bass Boost"
        case .vocalClarity: return "Vocal Clarity"
        case .acoustic: return "Acoustic"
        case .lateNight: return "Late Night"
        }
    }
}

public struct VideoBookmark: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let urlString: String
    public let timestampSeconds: Int
    public let note: String
    public let tabRawValue: Int
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        urlString: String,
        timestampSeconds: Int,
        note: String,
        tabRawValue: Int,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.timestampSeconds = max(0, timestampSeconds)
        self.note = note
        self.tabRawValue = tabRawValue
        self.createdAt = createdAt
    }

    public var formattedTime: String {
        let h = timestampSeconds / 3600
        let m = (timestampSeconds % 3600) / 60
        let s = timestampSeconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    public var jumpURL: URL? {
        guard var comps = URLComponents(string: urlString) else { return URL(string: urlString) }
        var items = comps.queryItems ?? []
        items.removeAll { $0.name == "t" }
        if timestampSeconds > 0 {
            items.append(URLQueryItem(name: "t", value: "\(timestampSeconds)s"))
        }
        comps.queryItems = items.isEmpty ? nil : items
        return comps.url
    }
}

public enum DownloadOption: String, CaseIterable, Sendable {
    case bestMP4 = "best_mp4"
    case q2160 = "2160p"
    case q1440 = "1440p"
    case q1080 = "1080p"
    case q720 = "720p"
    case q480 = "480p"
    case audioMP3 = "mp3"
    case audioM4A = "m4a"

    public var label: String {
        switch self {
        case .bestMP4: return "Best Available Video (MP4)"
        case .q2160: return "4K — 2160p (MP4)"
        case .q1440: return "2K — 1440p (MP4)"
        case .q1080: return "Full HD — 1080p (MP4)"
        case .q720: return "HD — 720p (MP4)"
        case .q480: return "SD — 480p (MP4)"
        case .audioMP3: return "Audio Only — MP3 (320kbps)"
        case .audioM4A: return "Audio Only — M4A (Best Audio)"
        }
    }

    public var badge: String {
        switch self {
        case .bestMP4: return "Best MP4"
        case .q2160: return "4K MP4"
        case .q1440: return "1440p MP4"
        case .q1080: return "1080p MP4"
        case .q720: return "720p MP4"
        case .q480: return "480p MP4"
        case .audioMP3: return "MP3"
        case .audioM4A: return "M4A"
        }
    }

    public var ytdlpArgs: [String] {
        switch self {
        case .bestMP4:
            return ["-f", "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b", "--merge-output-format", "mp4"]
        case .q2160:
            return ["-f", "bv*[height<=2160][ext=mp4]+ba[ext=m4a]/bv*[height<=2160]+ba/b[height<=2160]/b", "--merge-output-format", "mp4"]
        case .q1440:
            return ["-f", "bv*[height<=1440][ext=mp4]+ba[ext=m4a]/bv*[height<=1440]+ba/b[height<=1440]/b", "--merge-output-format", "mp4"]
        case .q1080:
            return ["-f", "bv*[height<=1080][ext=mp4]+ba[ext=m4a]/bv*[height<=1080]+ba/b[height<=1080]/b", "--merge-output-format", "mp4"]
        case .q720:
            return ["-f", "bv*[height<=720][ext=mp4]+ba[ext=m4a]/bv*[height<=720]+ba/b[height<=720]/b", "--merge-output-format", "mp4"]
        case .q480:
            return ["-f", "bv*[height<=480][ext=mp4]+ba[ext=m4a]/bv*[height<=480]+ba/b[height<=480]/b", "--merge-output-format", "mp4"]
        case .audioMP3:
            return ["-x", "--audio-format", "mp3", "--audio-quality", "0"]
        case .audioM4A:
            return ["-x", "--audio-format", "m4a", "--audio-quality", "0"]
        }
    }
}

public enum DownloadStatus: Equatable, Sendable {
    case downloading
    case processing
    case completed
    case failed(String)
    case cancelled
}
