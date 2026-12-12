// Presents local tour media with a static fallback and page-scoped playback lifetime.
// Present optional tour imagery or video with accessible playback controls.
// Scene changes and disappearance drive the playback model's resource lifecycle.

import SwiftUI
import AVKit
import AVFoundation

struct OnboardingMediaView: View {
    let page: OnboardingPage
    // Scene lifecycle value used to react when the interface becomes inactive or active.
    @Environment(\.scenePhase) private var scenePhase
    // Retain playback as local state for this view identity instead of recreating it in body.
    @State private var playback = OnboardingPlaybackViewModel()

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 16) {
            if page.video == nil || playback.unavailable || playback.player == nil {
                Image(page.image).resizable().scaledToFit()
                    // Apply the declared size and alignment constraints at this point in the view’s
                    // modifier chain.
                    .frame(maxHeight: 430).frame(maxWidth: .infinity)
                    // Supply an explicit human-readable name for assistive technologies.
                    .accessibilityLabel(page.imageDescription)
            }
            if let video = page.video {
                if let player = playback.player, !playback.unavailable {
                    VideoPlayer(player: player)
                        .aspectRatio(video.aspectRatio, contentMode: .fit)
                        .frame(maxHeight: 560).frame(maxWidth: .infinity)
                        .accessibilityLabel("Silent demonstration: browse a component and select it")
                    // Display native text; its value comes from this composition or the model values passed
                    // into it.
                    Text(playback.status.label).font(.subheadline)
                        // Expose a stable automation identifier; this is separate from the user-facing
                        // VoiceOver label.
                        .accessibilityIdentifier("onboardingPlaybackStatus")
                    ViewThatFits(in: .horizontal) {
                        // Arrange these controls or labels horizontally, using the declared spacing and
                        // alignment.
                        HStack { playbackActions }
                        VStack(alignment: .leading) { playbackActions }
                    }
                } else if playback.unavailable {
                    // Supply readable text and a symbol together; the surrounding label style controls
                    // their presentation.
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
        // Run the declared synchronization when this dependency changes; the layout continues to describe
        // current state.
        .onChange(of: scenePhase) { _, phase in if phase != .active { playback.pause() } }
        // Attach work to this view’s lifecycle; cancellation of asynchronous work remains cooperative.
        .task {
            // The async sequence lives with this view task and stops when the task is
            // canceled. An audio-session interruption pauses even this silent demonstration.
            for await _ in NotificationCenter.default.notifications(named: AVAudioSession.interruptionNotification).map({ _ in true }) {
                playback.pause()
            }
        }
        // Perform the declared cleanup or presentation update when this view leaves the rendered hierarchy.
        .onDisappear { playback.release() }
    }

    @ViewBuilder private var playbackActions: some View {
        // Keep the activation closure separate from the label: constructing the view does not run the
        // action.
        Button("Play demonstration", action: playback.play).buttonStyle(WorkshopButtonStyle())
            // Prevent activation when the supplied condition is true while keeping the control visible.
            .disabled(playback.status != .paused)
        Button("Pause demonstration", action: playback.pause).buttonStyle(WorkshopButtonStyle())
            .disabled(playback.status == .paused)
        Button("Replay demonstration") { playback.replay() }.buttonStyle(WorkshopButtonStyle())
    }
}
