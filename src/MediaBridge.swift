import Cocoa
import MediaPlayer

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
           let url = URL(string: state.artworkURL) {
            lastArtworkURL = state.artworkURL
            URLSession.shared.dataTask(with: url) { data, _, _ in
                guard let data = data, let image = NSImage(data: data) else { return }
                let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
                Task { @MainActor in
                    self.cachedArtwork = artwork
                    var updated = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
                    updated[MPMediaItemPropertyArtwork] = artwork
                    MPNowPlayingInfoCenter.default().nowPlayingInfo = updated
                }
            }.resume()
        }
    }
}
