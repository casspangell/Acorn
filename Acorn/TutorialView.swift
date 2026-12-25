import SwiftUI

// MARK: - Tutorial

/// The pages of the first-launch tutorial, in order.
enum TutorialStep: Int, CaseIterable, Identifiable {
    case welcome, newProject, openProject, takePhoto, play, photoDetail, deleteProject, celebrate

    var id: Int { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .welcome: "Welcome to Acorn"
        case .newProject: "Start a Project"
        case .openProject: "Open a Project"
        case .takePhoto: "Take Today’s Photo"
        case .play: "Watch It Grow"
        case .photoDetail: "See Each Day"
        case .deleteProject: "Delete a Project"
        case .celebrate: "Celebrate Milestones"
        }
    }

    var message: LocalizedStringKey {
        switch self {
        case .welcome:
            "Take one photo every day and watch your project grow. Tilt your phone and the lights in the sky drift along with it."
        case .newProject:
            "Tap the + button and give your project a name. Each project keeps its own photos."
        case .openProject:
            "Tap a project to see all of its photos. Tap its name at the top to go back to all of your projects."
        case .takePhoto:
            "Tap the camera button. A faint copy of your last photo helps you line up the same shot every day."
        case .play:
            "Tap the play button to turn your photos into a video that fades from one day to the next. Tap outside the video to close it."
        case .photoDetail:
            "Tap a photo to see it full size. Retake today’s photo, or remove one you don’t want."
        case .deleteProject:
            "The trash button deletes a project and all of its photos. You’ll always be asked first, because it can’t be undone."
        case .celebrate:
            "Your first photo and every full week of photos earn confetti. Each finished week becomes a row of seven."
        }
    }

    /// An animated, miniature copy of the app demonstrating this step.
    @ViewBuilder
    func demo(isActive: Bool) -> some View {
        switch self {
        case .welcome: WelcomeDemo(isActive: isActive)
        case .newProject: NewProjectDemo(isActive: isActive)
        case .openProject: OpenProjectDemo(isActive: isActive)
        case .takePhoto: TakePhotoDemo(isActive: isActive)
        case .play: PlayDemo(isActive: isActive)
        case .photoDetail: PhotoDetailDemo(isActive: isActive)
        case .deleteProject: DeleteProjectDemo(isActive: isActive)
        case .celebrate: CelebrateDemo(isActive: isActive)
        }
    }
}

/// A swipeable tour of every button, shown over the main screen on first launch.
/// Each page plays a looping animation of a finger using that part of the app.
struct TutorialView: View {
    /// Called when the tour is finished or skipped.
    let onFinish: () -> Void

    @State private var selection = TutorialStep.welcome

    private var isLastStep: Bool { selection == TutorialStep.allCases.last }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Skip") { onFinish() }
                    .opacity(isLastStep ? 0 : 1)
                    .disabled(isLastStep)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            TabView(selection: $selection) {
                ForEach(TutorialStep.allCases) { step in
                    TutorialPage(step: step, isActive: step == selection)
                        .tag(step)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                advance()
            } label: {
                Text(isLastStep ? "Get Started" : "Next")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
        }
        .background {
            // Dims and blurs the app behind, so the tour stands out but still feels part of it.
            Rectangle()
                .fill(.black.opacity(0.55))
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { onFinish() }
    }

    private func advance() {
        guard let next = TutorialStep(rawValue: selection.rawValue + 1) else {
            onFinish()
            return
        }
        withAnimation { selection = next }
    }
}

/// One page: the animated demo above a title and explanation.
private struct TutorialPage: View {
    let step: TutorialStep
    /// Only the page on screen animates, to save battery.
    let isActive: Bool

    var body: some View {
        VStack(spacing: 20) {
            // Scale the fixed-size mock screen to fit whatever space the text leaves.
            GeometryReader { proxy in
                let scale = min(
                    proxy.size.width / Mock.size.width,
                    proxy.size.height / Mock.size.height,
                    1.3
                )
                step.demo(isActive: isActive)
                    .scaleEffect(scale)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            // The text describes everything the animation shows.
            .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text(step.title)
                    .font(.title2.bold())
                Text(step.message)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .padding(.horizontal, 28)
        }
        .padding(.top, 8)
        // Leaves room for the page dots.
        .padding(.bottom, 44)
    }
}

// MARK: - Demos

/// Photos fill a project one by one, then the phone tilts to hint at the moving sky.
private struct WelcomeDemo: View {
    let isActive: Bool
    @State private var photoCount = 0
    @State private var tilt = 0.0

    var body: some View {
        MockScreen(isActive: isActive) {
            MockToolbar(icons: ["play", "camera"])
            MockProjectView(name: Mock.projectName, photoCount: photoCount)
        }
        .rotation3DEffect(.degrees(tilt), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
        .demoLoop(
            isActive: isActive,
            reset: { photoCount = 0; tilt = 0 },
            showEnd: { photoCount = 6 }
        ) {
            for count in 1...6 {
                withAnimation(.spring(duration: 0.5, bounce: 0.3)) { photoCount = count }
                try await demoPause(0.55)
            }
            try await demoPause(0.4)
            withAnimation(.easeInOut(duration: 0.9)) { tilt = -14 }
            try await demoPause(0.9)
            withAnimation(.easeInOut(duration: 1.2)) { tilt = 14 }
            try await demoPause(1.2)
            withAnimation(.easeInOut(duration: 0.9)) { tilt = 0 }
            try await demoPause(0.9)
        }
    }
}

/// Taps +, types a name, and taps Create; the new, empty project opens.
private struct NewProjectDemo: View {
    let isActive: Bool
    @State private var pointer = PointerState()
    @State private var isShowingAlert = false
    @State private var typedName = ""
    @State private var isProjectOpen = false

    private let alertHeight: CGFloat = 124

    var body: some View {
        MockScreen(isActive: isActive) {
            MockToolbar(icons: isProjectOpen ? ["play", "camera"] : ["plus"])
            if isProjectOpen {
                MockProjectView(name: Mock.projectName, photoCount: 0)
                    .transition(.opacity)
            } else {
                MockOverview(projects: [])
                    .transition(.opacity)
            }
            if isShowingAlert {
                MockAlert(
                    title: "New Project",
                    message: "Enter a name for the project.",
                    textField: typedName,
                    cancel: "Cancel",
                    confirm: "Create",
                    height: alertHeight
                )
                .transition(.scale(scale: 1.15).combined(with: .opacity))
            }
            MockPointer(state: pointer)
        }
        .demoLoop(
            isActive: isActive,
            reset: {
                pointer = PointerState()
                isShowingAlert = false
                typedName = ""
                isProjectOpen = false
            },
            showEnd: { isProjectOpen = true }
        ) {
            try await $pointer.move(to: MockToolbar.iconCenter(0, of: 1))
            try await $pointer.tap()
            withAnimation(.spring(duration: 0.35)) { isShowingAlert = true }
            try await demoPause(0.5)
            for character in Mock.projectName {
                typedName.append(character)
                try await demoPause(0.12)
            }
            try await $pointer.move(to: MockAlert.buttonCenter(.confirm, height: alertHeight))
            try await $pointer.tap()
            withAnimation(.easeOut(duration: 0.2)) { isShowingAlert = false }
            $pointer.hide()
            withAnimation(.easeInOut(duration: 0.4).delay(0.15)) { isProjectOpen = true }
            try await demoPause(0.6)
        }
    }
}

/// Taps a project's card to open it, then taps its name to go back.
private struct OpenProjectDemo: View {
    let isActive: Bool
    @State private var pointer = PointerState()
    @State private var isOpen = false

    private let photoCount = 5

    var body: some View {
        MockScreen(isActive: isActive) {
            MockToolbar(icons: isOpen ? ["play", "camera"] : ["plus"])
            if isOpen {
                MockProjectView(name: Mock.projectName, photoCount: photoCount)
                    .transition(
                        .scale(scale: 0.4, anchor: Mock.unitPoint(MockOverview.coverCenter(0)))
                            .combined(with: .opacity)
                    )
            } else {
                MockOverview(projects: [
                    MockOverview.Project(name: Mock.projectName, coverIndex: photoCount - 1),
                    MockOverview.Project(name: Mock.secondProjectName, coverIndex: 6),
                ])
                .transition(.opacity)
            }
            MockPointer(state: pointer)
        }
        .demoLoop(
            isActive: isActive,
            reset: { pointer = PointerState(); isOpen = false },
            showEnd: { isOpen = true }
        ) {
            try await $pointer.move(to: MockOverview.coverCenter(0))
            try await $pointer.tap()
            withAnimation(.spring(duration: 0.5)) { isOpen = true }
            try await demoPause(1.4)
            try await $pointer.move(to: MockProjectView.backButton)
            try await $pointer.tap()
            withAnimation(.spring(duration: 0.5)) { isOpen = false }
            try await demoPause(0.4)
            $pointer.hide()
        }
    }
}

/// Taps the camera, takes a photo over the faint guide, and the new photo joins the mosaic.
private struct TakePhotoDemo: View {
    let isActive: Bool
    @State private var pointer = PointerState()
    @State private var photoCount = 3
    @State private var isShowingCamera = false
    @State private var isFlashing = false

    var body: some View {
        MockScreen(isActive: isActive) {
            MockToolbar(icons: ["play", "camera"])
            MockProjectView(name: Mock.projectName, photoCount: photoCount)
            if isShowingCamera {
                // The new photo (index 3), with the previous one (index 2) faintly on top.
                MockCamera(liveIndex: 3, guideIndex: 2, isFlashing: isFlashing)
                    .transition(.move(edge: .bottom))
            }
            MockPointer(state: pointer)
        }
        .demoLoop(
            isActive: isActive,
            reset: {
                pointer = PointerState()
                photoCount = 3
                isShowingCamera = false
                isFlashing = false
            },
            showEnd: { photoCount = 4 }
        ) {
            try await $pointer.move(to: MockToolbar.iconCenter(1, of: 2))
            try await $pointer.tap()
            withAnimation(.easeInOut(duration: 0.4)) { isShowingCamera = true }
            try await demoPause(0.8)
            try await $pointer.move(to: MockCamera.shutterButton)
            try await $pointer.tap()
            withAnimation(.easeOut(duration: 0.08)) { isFlashing = true }
            try await demoPause(0.1)
            withAnimation(.easeIn(duration: 0.4)) { isFlashing = false }
            try await demoPause(0.4)
            $pointer.hide()
            withAnimation(.easeInOut(duration: 0.4)) { isShowingCamera = false }
            try await demoPause(0.45)
            withAnimation(.spring(duration: 0.5, bounce: 0.35)) { photoCount = 4 }
            try await demoPause(0.5)
        }
    }
}

/// Taps Play; the video fades through the photos, then a tap outside closes it.
private struct PlayDemo: View {
    let isActive: Bool
    @State private var pointer = PointerState()
    @State private var isPlaying = false
    @State private var frame = 0

    private let photoCount = 4

    var body: some View {
        MockScreen(isActive: isActive) {
            MockToolbar(icons: ["play", "camera"])
            MockProjectView(name: Mock.projectName, photoCount: photoCount)
            if isPlaying {
                MockVideoPlayer(photoIndex: frame)
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
            }
            MockPointer(state: pointer)
        }
        .demoLoop(
            isActive: isActive,
            reset: { pointer = PointerState(); isPlaying = false; frame = 0 },
            showEnd: { isPlaying = true }
        ) {
            try await $pointer.move(to: MockToolbar.iconCenter(0, of: 2))
            try await $pointer.tap()
            $pointer.hide()
            withAnimation(.spring(duration: 0.45)) { isPlaying = true }
            // Oldest to newest, with a cross-fade between each, like the real video.
            for index in 1..<photoCount {
                try await demoPause(1.0)
                withAnimation(.easeInOut(duration: 0.8)) { frame = index }
            }
            try await demoPause(1.2)
            try await $pointer.move(to: MockVideoPlayer.outsidePoint)
            try await $pointer.tap()
            withAnimation(.easeIn(duration: 0.3)) { isPlaying = false }
            $pointer.hide()
        }
    }
}

/// Opens a photo, points out Retake, then taps Remove and cancels the confirmation.
private struct PhotoDetailDemo: View {
    let isActive: Bool
    @State private var pointer = PointerState()
    @State private var isShowingDetail = false
    @State private var isConfirmingRemove = false

    private let photoCount = 4
    private let alertHeight: CGFloat = 112

    var body: some View {
        MockScreen(isActive: isActive) {
            MockToolbar(icons: ["play", "camera"])
            MockProjectView(name: Mock.projectName, photoCount: photoCount)
            if isShowingDetail {
                MockPhotoDetail(photoIndex: photoCount - 1)
                    .transition(
                        .scale(scale: 0.45, anchor: Mock.unitPoint(MockProjectView.largeTileCenter))
                            .combined(with: .opacity)
                    )
            }
            if isConfirmingRemove {
                MockAlert(
                    title: "Remove Photo?",
                    message: "This photo will be permanently deleted and cannot be recovered.",
                    cancel: "Cancel",
                    confirm: "Yes",
                    isDestructive: true,
                    height: alertHeight
                )
                .transition(.scale(scale: 1.15).combined(with: .opacity))
            }
            MockPointer(state: pointer)
        }
        .demoLoop(
            isActive: isActive,
            reset: { pointer = PointerState(); isShowingDetail = false; isConfirmingRemove = false },
            showEnd: { isShowingDetail = true }
        ) {
            try await $pointer.move(to: MockProjectView.largeTileCenter)
            try await $pointer.tap()
            withAnimation(.spring(duration: 0.45)) { isShowingDetail = true }
            try await demoPause(0.8)
            // Point at Retake without tapping it, then on to Remove.
            try await $pointer.move(to: MockPhotoDetail.retakeButton)
            try await demoPause(0.7)
            try await $pointer.move(to: MockPhotoDetail.removeButton)
            try await $pointer.tap()
            withAnimation(.spring(duration: 0.35)) { isConfirmingRemove = true }
            try await demoPause(1.4)
            try await $pointer.move(to: MockAlert.buttonCenter(.cancel, height: alertHeight))
            try await $pointer.tap()
            withAnimation(.easeOut(duration: 0.2)) { isConfirmingRemove = false }
            try await demoPause(0.5)
            try await $pointer.move(to: MockPhotoDetail.closeButton)
            try await $pointer.tap()
            withAnimation(.spring(duration: 0.45)) { isShowingDetail = false }
            $pointer.hide()
        }
    }
}

/// Taps the trash button; the warning appears, and the finger taps Cancel.
private struct DeleteProjectDemo: View {
    let isActive: Bool
    @State private var pointer = PointerState()
    @State private var isConfirming = false

    private let alertHeight: CGFloat = 128

    var body: some View {
        MockScreen(isActive: isActive) {
            MockToolbar(icons: ["play", "camera"])
            MockProjectView(name: Mock.projectName, photoCount: 5)
            if isConfirming {
                MockAlert(
                    title: "Delete “\(Mock.projectName)”?",
                    message: "The project and all of its photos will be permanently deleted. This cannot be undone.",
                    cancel: "Cancel",
                    confirm: "Delete",
                    isDestructive: true,
                    height: alertHeight
                )
                .transition(.scale(scale: 1.15).combined(with: .opacity))
            }
            MockPointer(state: pointer)
        }
        .demoLoop(
            isActive: isActive,
            reset: { pointer = PointerState(); isConfirming = false },
            showEnd: { isConfirming = true }
        ) {
            try await $pointer.move(to: MockProjectView.trashButton)
            try await $pointer.tap()
            withAnimation(.spring(duration: 0.35)) { isConfirming = true }
            try await demoPause(2.0)
            try await $pointer.move(to: MockAlert.buttonCenter(.cancel, height: alertHeight))
            try await $pointer.tap()
            withAnimation(.easeOut(duration: 0.2)) { isConfirming = false }
            $pointer.hide()
        }
    }
}

/// The seventh photo completes a week: it becomes a row of seven, and confetti bursts.
private struct CelebrateDemo: View {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var photoCount = 6
    @State private var isCelebrating = false

    var body: some View {
        MockScreen(isActive: isActive) {
            MockToolbar(icons: ["play", "camera"])
            MockProjectView(name: Mock.projectName, photoCount: photoCount)
            if isCelebrating {
                if !reduceMotion {
                    ConfettiView()
                        .frame(width: Mock.size.width, height: Mock.size.height)
                }
                MockCelebrationCard()
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .demoLoop(
            isActive: isActive,
            reset: { photoCount = 6; isCelebrating = false },
            showEnd: { photoCount = 7; isCelebrating = true }
        ) {
            try await demoPause(0.4)
            withAnimation(.spring(duration: 0.6, bounce: 0.25)) { photoCount = 7 }
            try await demoPause(0.6)
            withAnimation(.spring(duration: 0.5, bounce: 0.4)) { isCelebrating = true }
            try await demoPause(3.4)
            withAnimation(.easeOut(duration: 0.3)) { isCelebrating = false }
        }
    }
}

// MARK: - Animation helpers

private func demoPause(_ seconds: Double) async throws {
    try await Task.sleep(for: .seconds(seconds))
}

private extension View {
    /// Plays `script` over and over while the page is on screen, resetting between runs.
    /// With Reduce Motion on, it shows the end result instead of animating.
    func demoLoop(
        isActive: Bool,
        reset: @escaping () -> Void,
        showEnd: @escaping () -> Void,
        script: @escaping () async throws -> Void
    ) -> some View {
        modifier(DemoLoop(isActive: isActive, reset: reset, showEnd: showEnd, script: script))
    }
}

private struct DemoLoop: ViewModifier {
    let isActive: Bool
    let reset: () -> Void
    let showEnd: () -> Void
    let script: () async throws -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.task(id: isActive) {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) { reset() }
            guard isActive else { return }

            if reduceMotion {
                withTransaction(instant) { showEnd() }
                return
            }

            // Ends with a CancellationError when the page scrolls away.
            do {
                while true {
                    try await demoPause(0.6)
                    try await script()
                    try await demoPause(1.6)
                    withAnimation(.easeInOut(duration: 0.4)) { reset() }
                    try await demoPause(0.4)
                }
            } catch {}
        }
    }
}

/// Where the demo's finger is and what it's doing.
private struct PointerState {
    /// Starts just below the screen, so it slides in from the bottom.
    var position = CGPoint(x: 150, y: Mock.size.height + 40)
    var isVisible = false
    var isPressed = false
    /// Increases with each tap, to trigger the ripple.
    var tapCount = 0
}

private extension Binding where Value == PointerState {
    /// Glides the finger to `point` (in mock screen coordinates).
    func move(to point: CGPoint) async throws {
        withAnimation(.easeInOut(duration: 0.7)) {
            wrappedValue.position = point
            wrappedValue.isVisible = true
        }
        try await demoPause(0.85)
    }

    /// Presses down, sends out a ripple, and lifts.
    func tap() async throws {
        withAnimation(.easeIn(duration: 0.1)) { wrappedValue.isPressed = true }
        wrappedValue.tapCount += 1
        try await demoPause(0.15)
        withAnimation(.easeOut(duration: 0.15)) { wrappedValue.isPressed = false }
        try await demoPause(0.25)
    }

    func hide() {
        withAnimation(.easeOut(duration: 0.3)) { wrappedValue.isVisible = false }
    }
}

/// A pointing finger with a ripple each time it taps.
private struct MockPointer: View {
    let state: PointerState

    private struct Ripple {
        var scale = 0.3
        var opacity = 0.0
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Circle()
                .stroke(.white, lineWidth: 2)
                .frame(width: 36, height: 36)
                .keyframeAnimator(initialValue: Ripple(), trigger: state.tapCount) { content, ripple in
                    content
                        .scaleEffect(ripple.scale)
                        .opacity(ripple.opacity)
                } keyframes: { _ in
                    KeyframeTrack(\.scale) {
                        MoveKeyframe(0.3)
                        CubicKeyframe(1.6, duration: 0.5)
                    }
                    KeyframeTrack(\.opacity) {
                        MoveKeyframe(0.9)
                        LinearKeyframe(0, duration: 0.5)
                    }
                }
                .position(state.position)

            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: 30))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                .scaleEffect(state.isPressed ? 0.85 : 1, anchor: .topLeading)
                // Offset so the fingertip, not the middle of the hand, lands on the point.
                .position(x: state.position.x + 9, y: state.position.y + 14)
                .opacity(state.isVisible ? 1 : 0)
        }
        .frame(width: Mock.size.width, height: Mock.size.height)
        .allowsHitTesting(false)
    }
}

// MARK: - Mock screens

/// Shared sizes and sample content for the miniature screens.
private enum Mock {
    /// Every mock screen is laid out in this fixed space, so the finger can aim precisely.
    static let size = CGSize(width: 220, height: 440)
    static let cornerRadius: CGFloat = 32

    static let projectName = String(localized: "Garden", comment: "Sample project name in the tutorial.")
    static let secondProjectName = String(localized: "Sunsets", comment: "Sample project name in the tutorial.")

    /// A point in the mock screen as a unit point, for transition anchors.
    static func unitPoint(_ point: CGPoint) -> UnitPoint {
        UnitPoint(x: point.x / size.width, y: point.y / size.height)
    }
}

/// A phone-shaped frame with the app's moving sky behind the mock content.
private struct MockScreen<Content: View>: View {
    let isActive: Bool
    @ViewBuilder let content: Content

    var body: some View {
        ZStack(alignment: .topLeading) {
            CelestialBackground(isPaused: !isActive)
            Text(verbatim: "9:41")
                .font(.system(size: 10, weight: .semibold))
                .position(x: 32, y: 15)
            content
        }
        .frame(width: Mock.size.width, height: Mock.size.height)
        .clipShape(.rect(cornerRadius: Mock.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Mock.cornerRadius)
                .strokeBorder(.white.opacity(0.35), lineWidth: 3)
        }
        .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
    }
}

/// A stand-in photo: a colorful gradient with a symbol.
private struct MockPhoto: View {
    let index: Int
    var cornerRadius: CGFloat = 4

    private static let styles: [(Color, Color, String)] = [
        (.orange, .pink, "sun.max.fill"),
        (.green, .teal, "leaf.fill"),
        (.blue, .indigo, "drop.fill"),
        (.yellow, .orange, "camera.macro"),
        (.purple, .pink, "sparkles"),
        (.mint, .green, "tree.fill"),
        (.red, .orange, "sun.horizon.fill"),
    ]

    var body: some View {
        let style = Self.styles[index % Self.styles.count]
        LinearGradient(colors: [style.0, style.1], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                GeometryReader { proxy in
                    Image(systemName: style.2)
                        .font(.system(size: min(proxy.size.width, proxy.size.height) * 0.35))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
            .clipShape(.rect(cornerRadius: cornerRadius))
    }
}

/// The toolbar buttons at the top trailing corner.
private struct MockToolbar: View {
    let icons: [String]

    private static let iconWidth: CGFloat = 32
    private static let inset: CGFloat = 2
    private static let trailingEdge: CGFloat = 210
    private static let y: CGFloat = 40

    /// The center of icon `index` in a group of `count`.
    static func iconCenter(_ index: Int, of count: Int) -> CGPoint {
        CGPoint(x: trailingEdge - inset - (CGFloat(count - index) - 0.5) * iconWidth, y: y)
    }

    var body: some View {
        let width = CGFloat(icons.count) * Self.iconWidth + Self.inset * 2
        HStack(spacing: 0) {
            ForEach(icons, id: \.self) { icon in
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: Self.iconWidth, height: 30)
            }
        }
        .padding(.horizontal, Self.inset)
        .background(.white.opacity(0.14), in: .capsule)
        .position(x: Self.trailingEdge - width / 2, y: Self.y)
        .frame(width: Mock.size.width, height: Mock.size.height)
    }
}

/// The overview of projects: two cards per row, or the empty state.
private struct MockOverview: View {
    struct Project: Identifiable {
        let name: String
        let coverIndex: Int?
        var id: String { name }
    }

    let projects: [Project]

    private static let cardSize = CGSize(width: 95, height: 113)

    static func coverCenter(_ index: Int) -> CGPoint {
        CGPoint(x: 57.5 + CGFloat(index % 2) * 105, y: 125.5 + CGFloat(index / 2) * 125)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if projects.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "camera")
                        .font(.system(size: 26))
                        .foregroundStyle(.secondary)
                    Text("No Projects")
                        .font(.system(size: 15, weight: .bold))
                    Text("Tap the + button to start your first project.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(width: 160)
                .position(x: Mock.size.width / 2, y: Mock.size.height / 2)
            }

            ForEach(Array(projects.enumerated()), id: \.element.id) { index, project in
                card(for: project, isCurrent: index == 0)
                    .frame(width: Self.cardSize.width, height: Self.cardSize.height)
                    .position(
                        x: 57.5 + CGFloat(index % 2) * 105,
                        y: 116.5 + CGFloat(index / 2) * 125
                    )
            }
        }
        .frame(width: Mock.size.width, height: Mock.size.height, alignment: .topLeading)
    }

    private func card(for project: Project, isCurrent: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 3) {
                Image(systemName: isCurrent ? "checkmark.circle.fill" : "circle")
                Text(verbatim: project.name)
                    .lineLimit(1)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .frame(height: 13)

            Group {
                if let coverIndex = project.coverIndex {
                    MockPhoto(index: coverIndex, cornerRadius: 12)
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.white.opacity(0.1))
                        .overlay {
                            Image(systemName: "camera")
                                .foregroundStyle(.secondary)
                        }
                }
            }
            .frame(width: Self.cardSize.width, height: Self.cardSize.width)
        }
    }
}

/// An open project: its name and trash button, then the week's mosaic and rows of seven.
private struct MockProjectView: View {
    let name: String
    let photoCount: Int

    static let backButton = CGPoint(x: 50, y: 70)
    static let trashButton = CGPoint(x: 198, y: 70)
    /// The newest photo's big tile, at the top-left of the mosaic.
    static let largeTileCenter = CGPoint(x: 59.5, y: 137.5)

    var body: some View {
        // Photo indexes, newest first, split the way the app splits them.
        let newestFirst = Array((0..<photoCount).reversed())
        let currentWeek = Array(newestFirst.prefix(photoCount % 7))
        let completed = Array(newestFirst.dropFirst(photoCount % 7))
        let weeks = stride(from: 0, to: completed.count, by: 7).map {
            Array(completed[$0..<min($0 + 7, completed.count)])
        }

        ZStack(alignment: .topLeading) {
            HStack(spacing: 5) {
                Image(systemName: "chevron.backward")
                Text(verbatim: name)
            }
            .font(.system(size: 15, weight: .bold))
            .frame(height: 24)
            .offset(x: 14, y: 58)

            Image(systemName: "trash")
                .font(.system(size: 14))
                .foregroundStyle(.red)
                .position(Self.trashButton)

            VStack(alignment: .leading, spacing: 2) {
                if photoCount == 0 {
                    Text("No photos yet.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 6)
                }
                if !currentWeek.isEmpty {
                    MosaicLayout(photoCount: currentWeek.count) {
                        ForEach(currentWeek, id: \.self) { index in
                            MockPhoto(index: index)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                }
                ForEach(weeks, id: \.self) { week in
                    HStack(spacing: 2) {
                        ForEach(week, id: \.self) { index in
                            MockPhoto(index: index)
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                }
            }
            .frame(width: 200, alignment: .topLeading)
            .offset(x: 10, y: 88)
        }
        .frame(width: Mock.size.width, height: Mock.size.height, alignment: .topLeading)
    }
}

/// The camera: the live view, the last photo faintly on top as a guide, and the shutter.
private struct MockCamera: View {
    let liveIndex: Int
    let guideIndex: Int?
    let isFlashing: Bool

    static let shutterButton = CGPoint(x: 110, y: 392)

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black

            ZStack {
                MockPhoto(index: liveIndex, cornerRadius: 0)
                if let guideIndex {
                    MockPhoto(index: guideIndex, cornerRadius: 0)
                        .opacity(0.35)
                }
            }
            .frame(width: Mock.size.width, height: 293)
            .position(x: Mock.size.width / 2, y: 200)

            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 30)
                .background(.white.opacity(0.14), in: .circle)
                .position(x: 24, y: 42)

            ZStack {
                Circle()
                    .stroke(.white, lineWidth: 3)
                    .frame(width: 54, height: 54)
                Circle()
                    .fill(.white)
                    .frame(width: 44, height: 44)
            }
            .position(Self.shutterButton)

            Color.white
                .opacity(isFlashing ? 1 : 0)
        }
        .frame(width: Mock.size.width, height: Mock.size.height)
    }
}

/// The video player over a dimmed backdrop, cross-fading between photos.
private struct MockVideoPlayer: View {
    let photoIndex: Int

    /// A spot on the backdrop, outside the video, that closes it.
    static let outsidePoint = CGPoint(x: 110, y: 385)

    var body: some View {
        ZStack {
            Color.black.opacity(0.65)

            ZStack {
                MockPhoto(index: photoIndex, cornerRadius: 0)
                    .id(photoIndex)
                    .transition(.opacity)
            }
            .frame(width: 180, height: 240)
            .clipShape(.rect(cornerRadius: 12))
            .position(x: Mock.size.width / 2, y: 200)
        }
        .frame(width: Mock.size.width, height: Mock.size.height)
    }
}

/// A photo opened full size, with its day and date, and Retake and Remove buttons.
private struct MockPhotoDetail: View {
    let photoIndex: Int

    static let closeButton = CGPoint(x: 24, y: 42)
    static let retakeButton = CGPoint(x: 110, y: 372)
    static let removeButton = CGPoint(x: 110, y: 408)

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black

            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 30)
                .background(.white.opacity(0.14), in: .circle)
                .position(Self.closeButton)

            VStack(spacing: 1) {
                Text(Date.now, format: .dateTime.weekday(.wide))
                    .font(.system(size: 13, weight: .bold))
                Text(Date.now, format: .dateTime.month(.abbreviated).day().year().hour().minute())
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            .position(x: Mock.size.width / 2, y: 42)

            MockPhoto(index: photoIndex, cornerRadius: 0)
                .frame(width: Mock.size.width, height: 293)
                .position(x: Mock.size.width / 2, y: 205)

            button("Retake", systemImage: "arrow.counterclockwise", color: .white)
                .position(Self.retakeButton)
            button("Remove", systemImage: "trash", color: .red)
                .position(Self.removeButton)
        }
        .frame(width: Mock.size.width, height: Mock.size.height)
    }

    private func button(_ title: LocalizedStringKey, systemImage: String, color: Color) -> some View {
        Label(title, systemImage: systemImage)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .frame(height: 28)
            .background(.white.opacity(0.14), in: .capsule)
    }
}

/// A system-style alert with an optional text field and two buttons.
private struct MockAlert: View {
    enum ButtonPosition { case cancel, confirm }

    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var textField: String?
    let cancel: LocalizedStringKey
    let confirm: LocalizedStringKey
    var isDestructive = false
    let height: CGFloat

    private static let width: CGFloat = 190
    private static let buttonRowHeight: CGFloat = 34
    private static let center = CGPoint(x: Mock.size.width / 2, y: 210)

    static func buttonCenter(_ position: ButtonPosition, height: CGFloat) -> CGPoint {
        let offset = width / 4
        return CGPoint(
            x: center.x + (position == .cancel ? -offset : offset),
            y: center.y + height / 2 - buttonRowHeight / 2
        )
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.3)

            VStack(spacing: 0) {
                VStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                    Text(message)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    if let textField {
                        HStack(spacing: 1) {
                            Text(verbatim: textField)
                            Rectangle()
                                .fill(.tint)
                                .frame(width: 1.5, height: 13)
                            Spacer(minLength: 0)
                        }
                        .font(.system(size: 11))
                        .padding(.horizontal, 6)
                        .frame(height: 24)
                        .background(.black.opacity(0.3), in: .rect(cornerRadius: 6))
                        .padding(.top, 4)
                    }
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .frame(maxHeight: .infinity)

                Divider()

                HStack(spacing: 0) {
                    Text(cancel)
                        .frame(maxWidth: .infinity)
                    Divider()
                    Text(confirm)
                        .fontWeight(.semibold)
                        .foregroundStyle(isDestructive ? AnyShapeStyle(.red) : AnyShapeStyle(.tint))
                        .frame(maxWidth: .infinity)
                }
                .font(.system(size: 12))
                .frame(height: Self.buttonRowHeight)
            }
            .frame(width: Self.width, height: height)
            .background(.regularMaterial, in: .rect(cornerRadius: 14))
            .position(Self.center)
        }
        .frame(width: Mock.size.width, height: Mock.size.height)
    }
}

/// A small copy of the milestone celebration note.
private struct MockCelebrationCard: View {
    var body: some View {
        let celebration = Celebration.weeks(1)
        VStack(spacing: 4) {
            Image(systemName: "party.popper.fill")
                .font(.system(size: 24))
                .foregroundStyle(.orange)
            Text(celebration.title)
                .font(.system(size: 15, weight: .bold))
            Text(celebration.message)
                .font(.system(size: 10))
                .multilineTextAlignment(.center)
        }
        .padding(14)
        .frame(width: 170)
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        .position(x: Mock.size.width / 2, y: 220)
        .frame(width: Mock.size.width, height: Mock.size.height)
    }
}

#Preview("Tutorial") {
    ZStack {
        CelestialBackground()
            .ignoresSafeArea()
        TutorialView {}
    }
}
