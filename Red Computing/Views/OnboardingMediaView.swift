// Presents local tour media with a static fallback and page-scoped playback lifetime.

import SwiftUI
import AVKit
import AVFoundation

struct OnboardingMediaView: View {
    let page: OnboardingPage
    @Environment(\.scenePhase) private var scenePhase
    @State private var playback = OnboardingPlaybackViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if page.video == nil || playback.unavailable || playback.player == nil {
                Image(page.image).resizable().scaledToFit()
                    .frame(maxHeight: 430).frame(maxWidth: .infinity)
                    .accessibilityLabel(page.imageDescription)
            }
            if let video = page.video {
                if let player = playback.player, !playback.unavailable {
                    VideoPlayer(player: player)
                        .aspectRatio(video.aspectRatio, contentMode: .fit)
                        .frame(maxHeight: 560).frame(maxWidth: .infinity)
                        .accessibilityLabel("Silent demonstration: browse a component and select it")
                    Text(playback.status.label).font(.subheadline)
                        .accessibilityIdentifier("onboardingPlaybackStatus")
                    ViewThatFits(in: .horizontal) {
                        HStack { playbackActions }
                        VStack(alignment: .leading) { playbackActions }
                    }
                } else if playback.unavailable {
                    Label("Video unavailable. The screenshot and instructions below describe the same interaction.", systemImage: "video.slash")
                }
                Text("In the demonstration, the processor browser scrolls from a product’s details to its compatibility checks. Choosing Select changes the control to Selected. To try this yourself, open a category in My Builds; return there after selecting to see your working draft. No sound is needed.")
                    .font(.subheadline)
            }
        }
        // Prepare media only while active. Returning to the foreground prepares a
        // missing player but does not resume playback without an explicit user action.
        .task(id: scenePhase) {
            guard let name = page.video?.resource, scenePhase == .active else { playback.pause(); return }
            if playback.player == nil {
                await playback.prepare(url: Bundle.main.url(forResource: name, withExtension: "mp4"))
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { playback.pause() } }
        .task {
            // The async sequence lives with this view task and stops when the task is
            // canceled. An audio-session interruption pauses even this silent demonstration.
            for await _ in NotificationCenter.default.notifications(named: AVAudioSession.interruptionNotification).map({ _ in true }) {
                playback.pause()
            }
        }
        .onDisappear { playback.release() }
    }

    @ViewBuilder private var playbackActions: some View {
        Button("Play demonstration", action: playback.play).buttonStyle(WorkshopButtonStyle())
            .disabled(playback.status != .paused)
        Button("Pause demonstration", action: playback.pause).buttonStyle(WorkshopButtonStyle())
            .disabled(playback.status == .paused)
        Button("Replay demonstration") { playback.replay() }.buttonStyle(WorkshopButtonStyle())
    }
}
