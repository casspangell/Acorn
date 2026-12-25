import SwiftUI

@main struct AcornApp: App {
    /// Whether the handwritten-title splash screen is still showing.
    @State private var isShowingSplash = true
    /// The main screen starts invisible and fades in over the splash once the title expands.
    @State private var mainScreenOpacity = 0.0

    /// How long the main screen takes to fade in.
    private let fadeInSeconds = 3.0

    var body: some Scene {
        WindowGroup {
            ZStack {
                if isShowingSplash {
                    SplashView {
                        withAnimation(.easeInOut(duration: fadeInSeconds)) {
                            mainScreenOpacity = 1
                        } completion: {
                            // The main screen now fully covers the splash, so remove it.
                            isShowingSplash = false
                        }
                    }
                }

                // Drawn above the splash so it fades in over it. It loads photos
                // in the meantime, so they're ready when it appears.
                ContentView()
                    .opacity(mainScreenOpacity)
                    // Not tappable or read by VoiceOver until it has started to appear.
                    .allowsHitTesting(mainScreenOpacity > 0)
                    .accessibilityHidden(mainScreenOpacity == 0)
            }
        }
    }
}
