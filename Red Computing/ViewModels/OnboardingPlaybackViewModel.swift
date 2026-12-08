// Owns one local tour player and rejects stale asynchronous loads when its page changes.

import Foundation
import AVFoundation
import Observation

/// Playback presentation state: one lazily created local player for the visible page.
@MainActor
@Observable
final class OnboardingPlaybackViewModel {
    enum Status: Equatable {
        case paused, playing, waiting
        var label: String {
            switch self {
            case .paused: String(localized: "Playback paused")
            case .playing: String(localized: "Playing silently")
            case .waiting: String(localized: "Preparing playback")
            }
        }
    }
    private(set) var status = Status.paused
    private(set) var player: AVPlayer?
    private(set) var unavailable = false
    private var generation = UUID()
    @ObservationIgnored private var playbackObservation: NSKeyValueObservation?
    @ObservationIgnored private var observation: NSKeyValueObservation?

    func prepare(url: URL?) async {
        release()
        // Capture this page's lifetime so a late load or observer callback cannot replace a newer player.
        let request = generation
        guard let url else { unavailable = true; return }
        do {
            let asset = AVURLAsset(url: url)
            let playable = try await asset.load(.isPlayable)
            // Cancellation handles a task that was stopped; the generation check below
            // also handles an older task that finished after another page prepared its player.
            try Task.checkCancellation()
            guard request == generation else { return }
            guard playable else { unavailable = true; return }
            let item = AVPlayerItem(asset: asset)
            let player = AVPlayer(playerItem: item)
            player.isMuted = true
            player.actionAtItemEnd = .pause
            self.player = player
            playbackObservation = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] player, _ in
                let status: Status
                switch player.timeControlStatus {
                case .paused: status = .paused
                case .playing: status = .playing
                case .waitingToPlayAtSpecifiedRate: status = .waiting
                @unknown default: status = .paused
                }
                // Move the callback's value onto the UI actor. Check the page identity again
                // inside the task because the page can change while this update is waiting.
                Task { @MainActor [weak self] in
                    guard let self, self.generation == request else { return }
                    self.status = status
                }
            }
            observation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
                let failed = item.status == .failed
                Task { @MainActor [weak self] in
                    guard let self, self.generation == request, failed else { return }
                    self.unavailable = true
                    self.player?.pause()
                }
            }
        } catch {
            if request == generation && !Task.isCancelled { unavailable = true }
        }
    }

    func play() { player?.play() }
    func pause() { player?.pause() }
    func release() {
        // Invalidate pending loads and callbacks before releasing observations/player.
        // An old callback already queued on the main actor will fail its identity check.
        generation = UUID()
        observation = nil
        playbackObservation = nil
        status = .paused
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        unavailable = false
    }
    func replay() {
        guard let player else { return }
        player.seek(to: .zero)
        player.play()
    }
}

