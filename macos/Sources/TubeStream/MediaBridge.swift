import Cocoa
import MediaPlayer
import TubeStreamCore

struct NowPlayingState {
    let tab: ServiceTab
    let title: String
    let artist: String
    let artworkURL: String
    let duration: Double
    let currentTime: Double
    let isPlaying: Bool
    let playbackRate: Double
}

@MainActor
final class MediaBridge {
    static let shared = MediaBridge()

    var onPlayPause: (() -> Void)?
    var onPlay: (() -> Void)?
    var onPause: (() -> Void)?
    var onNext: (() -> Void)?
    var onPrevious: (() -> Void)?
    var onArtworkColorExtracted: ((NSColor) -> Void)?

    private var lastArtworkURL: String = ""
    private var cachedArtwork: MPMediaItemArtwork?

    private init() {
        setupRemoteCommands()
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onPlayPause?() }
            return .success
        }

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onPlay?() }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onPause?() }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onNext?() }
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onPrevious?() }
            return .success
        }
    }

    func update(state: NowPlayingState) {
        let center = MPNowPlayingInfoCenter.default()
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: state.title.isEmpty ? state.tab.title : state.title,
            MPMediaItemPropertyArtist: state.artist.isEmpty ? state.tab.title : state.artist,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: state.currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: state.isPlaying ? state.playbackRate : 0.0
        ]
        if state.duration.isFinite && state.duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = state.duration
        }
        if let art = cachedArtwork, lastArtworkURL == state.artworkURL {
            info[MPMediaItemPropertyArtwork] = art
        }

        center.nowPlayingInfo = info
        center.playbackState = state.isPlaying ? .playing : .paused

        if !state.artworkURL.isEmpty && state.artworkURL != lastArtworkURL,
           let url = URL(string: state.artworkURL),
           URLValidator.isTrustedArtworkURL(url) {
            lastArtworkURL = state.artworkURL
            URLSession.shared.dataTask(with: url) { data, response, _ in
                guard let http = response as? HTTPURLResponse,
                      http.statusCode == 200,
                      let data = data,
                      data.count <= 5_000_000,
                      let image = NSImage(data: data) else { return }
                let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
                let tint = Self.extractDarkAccentColor(from: image)
                Task { @MainActor in
                    self.cachedArtwork = artwork
                    var updated = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
                    updated[MPMediaItemPropertyArtwork] = artwork
                    MPNowPlayingInfoCenter.default().nowPlayingInfo = updated
                    if let c = tint {
                        self.onArtworkColorExtracted?(c)
                    }
                }
            }.resume()
        }
    }

    private nonisolated static func extractDarkAccentColor(from image: NSImage) -> NSColor? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        let w = rep.pixelsWide
        let h = rep.pixelsHigh
        guard w > 0 && h > 0 else { return nil }

        var rSum: CGFloat = 0, gSum: CGFloat = 0, bSum: CGFloat = 0
        var count: CGFloat = 0
        let stepX = max(1, w / 12)
        let stepY = max(1, h / 12)

        for x in stride(from: 0, to: w, by: stepX) {
            for y in stride(from: 0, to: h, by: stepY) {
                if let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) {
                    rSum += c.redComponent
                    gSum += c.greenComponent
                    bSum += c.blueComponent
                    count += 1
                }
            }
        }
        guard count > 0 else { return nil }
        let r = (rSum / count) * 0.24 + 0.04
        let g = (gSum / count) * 0.24 + 0.04
        let b = (bSum / count) * 0.24 + 0.05
        return NSColor(srgbRed: min(0.35, r), green: min(0.35, g), blue: min(0.35, b), alpha: 1.0)
    }
}
