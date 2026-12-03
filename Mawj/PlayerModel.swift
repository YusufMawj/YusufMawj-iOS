import Foundation
import AVFoundation
import MediaPlayer

final class PlayerModel: ObservableObject {
    static let shared = PlayerModel()

    @Published var current: Track?
    @Published var isPlaying = false
    @Published var position: Double = 0
    @Published var duration: Double = 0
    @Published var error: String?

    let player = AVPlayer()
    private var timeObs: Any?

    private init() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default)
        try? s.setActive(true)
        timeObs = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] t in
            self?.tick(t)
        }
        NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] _ in
            self?.isPlaying = false
            self?.updateNowPlaying()
        }
        setupRemote()
    }

    private func tick(_ t: CMTime) {
        position = t.seconds.isFinite ? t.seconds : 0
        if let d = player.currentItem?.duration.seconds, d.isFinite { duration = d }
        isPlaying = player.rate != 0
        updateNowPlaying()
    }

    func play(_ t: Track) {
        guard let u = URL(string: t.url) else { error = "رابط غير صالح"; return }
        error = nil
        current = t
        position = 0
        duration = 0
        player.replaceCurrentItem(with: AVPlayerItem(url: u))
        player.play()
        isPlaying = true
        try? AVAudioSession.sharedInstance().setActive(true)
        updateNowPlaying()
    }

    func toggle() {
        if player.rate != 0 { player.pause(); isPlaying = false } else { player.play(); isPlaying = true }
        updateNowPlaying()
    }

    func seek(_ s: Double) {
        player.seek(to: CMTime(seconds: s, preferredTimescale: 600))
        position = s
    }

    func skip(_ d: Double) { seek(max(0, min(position + d, duration > 0 ? duration : position + d))) }

    private func updateNowPlaying() {
        guard let t = current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: t.title,
            MPMediaItemPropertyArtist: t.subtitle,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func setupRemote() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            self?.player.play(); self?.isPlaying = true; return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            self?.player.pause(); self?.isPlaying = false; return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.toggle(); return .success
        }
        c.skipForwardCommand.preferredIntervals = [15]
        c.skipForwardCommand.addTarget { [weak self] _ in
            self?.skip(15); return .success
        }
        c.skipBackwardCommand.preferredIntervals = [15]
        c.skipBackwardCommand.addTarget { [weak self] _ in
            self?.skip(-15); return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            if let e = e as? MPChangePlaybackPositionCommandEvent { self?.seek(e.positionTime) }
            return .success
        }
    }
}
