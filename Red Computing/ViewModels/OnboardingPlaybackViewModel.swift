// Owns one local tour player and rejects stale asynchronous loads when its page changes.
// Own the player's loading, playback, observation, and release lifecycle.
// Generation checks prevent work for an older media request from replacing a newer one.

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
    // Current status value interpreted by the appropriate presentation or domain rules.
    private(set) var status = Status.paused
    // Player owned by the playback presentation model and released when its lifecycle ends.
    private(set) var player: AVPlayer?
    private(set) var unavailable = false
    // Request sequence used to ignore a completion belonging to an older media preparation.
    // Invalidate earlier requests before removing the player and observers; an already queued callback will
    // fail its identity check.
    private var generation = UUID()
    // Retained playback observation so its lifetime can be ended explicitly.
    @ObservationIgnored private var playbackObservation: NSKeyValueObservation?
    // Retained observation whose lifetime follows the playback model.
    @ObservationIgnored private var observation: NSKeyValueObservation?

    // Prepare the requested bundled video asynchronously and ignore results from superseded preparation
    // generations.
    func prepare(url: URL?) async {
        release()
        // Capture this page's lifetime so a late load or observer callback cannot replace a newer player.
        // Capture this preparation’s identity so later asynchronous callbacks can detect a superseded page.
        let request = generation
        guard let url else { unavailable = true; return }
        do {
            let asset = AVURLAsset(url: url)
            let playable = try await asset.load(.isPlayable)
            // Cancellation handles a task that was stopped; the generation check below
            // also handles an older task that finished after another page prepared its player.
            // Cooperate with the view-scoped task’s cancellation before installing a player that is no
            // longer needed.
            try Task.checkCancellation()
            // Cancellation and identity checks cover different cases: an older completed load can still be
            // stale.
            guard request == generation else { return }
            guard playable else { unavailable = true; return }
            let item = AVPlayerItem(asset: asset)
            let player = AVPlayer(playerItem: item)
            // Tour media is intentionally silent; the explicit controls still expose whether playback is
            // active.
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
                // Return observer updates to the UI actor without letting the callback retain an obsolete
                // presentation model forever.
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

    // Request playback from the currently retained player; this does not recreate the media model.
    func play() { player?.play() }
    // Pause playback while retaining the player for a possible continuation.
    func pause() { player?.pause() }
    // Invalidate the current preparation and remove observations/player resources when the media view is
    // finished.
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
    // Return the current item to its start and request playback through the existing player.
    func replay() {
        guard let player else { return }
        player.seek(to: .zero)
        player.play()
    }
}

