import SwiftUI

// MARK: - Tutorial

/// The pages of the first-launch tutorial, in order.
enum TutorialStep: Int, CaseIterable, Identifiable {
    case welcome, newProject, openProject, takePhoto, play, photoDetail, renameProject, deleteProject

    var id: Int { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .welcome: "Welcome to Acorn"
        case .newProject: "Start a Project"
        case .openProject: "Open a Project"
        case .takePhoto: "Take Today’s Photo"
        case .play: "Watch It Grow"
        case .photoDetail: "See Each Day"
        case .renameProject: "Rename a Project"
        case .deleteProject: "Delete a Project"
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
        case .renameProject:
            "Open a project and tap the gear button. Type a new name, then tap Save."
        case .deleteProject:
            "Open a project and tap the gear button to open its settings. Delete Project is at the bottom. You’ll always be asked first, because it can’t be undone."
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
        case .renameProject: RenameProjectDemo(isActive: isActive)
        case .deleteProject: DeleteProjectDemo(isActive: isActive)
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

    /// Enough projects to show the overview's mosaic of different card sizes.
    private var projects: [MockOverview.Project] {
        Mock.overviewProjectNames.enumerated().map { index, name in
            MockOverview.Project(name: name, coverIndex: name == Mock.projectName ? photoCount - 1 : index + 5)
        }
    }

    /// Where the project this demo opens sits in the overview.
    private var openedIndex: Int {
        projects.firstIndex { $0.name == Mock.projectName } ?? 0
    }

    var body: some View {
        MockScreen(isActive: isActive) {
            MockToolbar(icons: isOpen ? ["play", "camera"] : ["plus"])
            if isOpen {
                MockProjectView(name: Mock.projectName, photoCount: photoCount)
                    .transition(
                        .scale(scale: 0.4, anchor: Mock.unitPoint(MockOverview.coverCenter(openedIndex, of: projects.count)))
                            .combined(with: .opacity)
                    )
            } else {
                MockOverview(projects: projects, currentIndex: openedIndex)
                .transition(.opacity)
            }
            MockPointer(state: pointer)
        }
        .demoLoop(
            isActive: isActive,
            reset: { pointer = PointerState(); isOpen = false },
            showEnd: { isOpen = true }
        ) {
            try await $pointer.move(to: MockOverview.coverCenter(openedIndex, of: projects.count))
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

/// Taps the gear button to open Project Settings, types a new name, and taps Save;
/// the open project's title changes to the new name.
private struct RenameProjectDemo: View {
    let isActive: Bool
    @State private var pointer = PointerState()
    @State private var isShowingSettings = false
    @State private var isEditing = false
    @State private var fieldText = Mock.projectName
    @State private var projectName = Mock.projectName

    var body: some View {
        MockScreen(isActive: isActive) {
            MockToolbar(icons: ["play", "camera"])
            MockProjectView(name: projectName, photoCount: 5)
            if isShowingSettings {
                MockProjectSettings(name: fieldText, isEditing: isEditing)
                    .transition(.move(edge: .bottom))
            }
            MockPointer(state: pointer)
        }
        .demoLoop(
            isActive: isActive,
            reset: {
                pointer = PointerState()
                isShowingSettings = false
                isEditing = false
                fieldText = Mock.projectName
                projectName = Mock.projectName
            },
            showEnd: { projectName = Mock.renamedProjectName }
        ) {
            try await $pointer.move(to: MockProjectView.settingsButton)
            try await $pointer.tap()
            withAnimation(.spring(duration: 0.45)) { isShowingSettings = true }
            try await demoPause(0.8)
            try await $pointer.move(to: MockProjectSettings.nameField)
            try await $pointer.tap()
            isEditing = true
            $pointer.hide()
            try await demoPause(0.4)
            // Clear the old name, then type the new one a letter at a time.
            fieldText = ""
            try await demoPause(0.3)
            for character in Mock.renamedProjectName {
                fieldText.append(character)
                try await demoPause(0.12)
            }
            try await demoPause(0.6)
            try await $pointer.move(to: MockProjectSettings.saveButton)
            try await $pointer.tap()
            isEditing = false
            withAnimation(.spring(duration: 0.4)) { isShowingSettings = false }
            withAnimation(.easeInOut(duration: 0.3)) { projectName = fieldText }
            $pointer.hide()
        }
    }
}

/// Taps the gear button to open Project Settings, taps Delete Project at the bottom;
/// the warning appears, and the finger taps Cancel, then closes the settings.
private struct DeleteProjectDemo: View {
    let isActive: Bool
    @State private var pointer = PointerState()
    @State private var isShowingSettings = false
    @State private var isConfirming = false

    private let alertHeight: CGFloat = 128

    var body: some View {
        MockScreen(isActive: isActive) {
            MockToolbar(icons: ["play", "camera"])
            MockProjectView(name: Mock.projectName, photoCount: 5)
            if isShowingSettings {
                MockProjectSettings(name: Mock.projectName)
                    .transition(.move(edge: .bottom))
            }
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
            reset: { pointer = PointerState(); isShowingSettings = false; isConfirming = false },
            showEnd: { isShowingSettings = true; isConfirming = true }
        ) {
            try await $pointer.move(to: MockProjectView.settingsButton)
            try await $pointer.tap()
            withAnimation(.spring(duration: 0.45)) { isShowingSettings = true }
            try await demoPause(0.8)
            try await $pointer.move(to: MockProjectSettings.deleteButton)
            try await $pointer.tap()
            withAnimation(.spring(duration: 0.35)) { isConfirming = true }
            try await demoPause(2.0)
            try await $pointer.move(to: MockAlert.buttonCenter(.cancel, height: alertHeight))
            try await $pointer.tap()
            withAnimation(.easeOut(duration: 0.2)) { isConfirming = false }
            try await demoPause(0.5)
            try await $pointer.move(to: MockProjectSettings.cancelButton)
            try await $pointer.tap()
            withAnimation(.spring(duration: 0.4)) { isShowingSettings = false }
            $pointer.hide()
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
    /// The sample projects in the overview, in order. Includes `projectName`, the one the tutorial opens.
    static let overviewProjectNames = [
        String(localized: "Weight Loss", comment: "Sample project name in the tutorial."),
        String(localized: "Sunset", comment: "Sample project name in the tutorial."),
        projectName,
        String(localized: "Hikes", comment: "Sample project name in the tutorial."),
        String(localized: "Puppy", comment: "Sample project name in the tutorial."),
    ]
    static let renamedProjectName = String(localized: "My Garden", comment: "Sample new project name typed in the tutorial's rename demo.")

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
    /// The project marked as current with a checkmark.
    var currentIndex = 0

    // The overview's layout, scaled down to the mock screen.
    private static let inset: CGFloat = 10
    private static let spacing: CGFloat = 10
    private static let rowSpacing: CGFloat = 12
    private static let top: CGFloat = 60
    /// Room for a two-line name above each cover, plus the gap below it.
    /// Longer names wrap upward into the gap above instead of being cut off.
    private static let headerHeight: CGFloat = 31

    /// The cover of every card, arranged as the same mosaic the real overview uses.
    static func coverFrames(count: Int) -> [CGRect] {
        let width = Mock.size.width - inset * 2
        var frames: [CGRect] = []
        var y = top
        for shape in OverviewMosaic.rowShapes(for: count) {
            let columns = CGFloat(shape.spans.reduce(0, +))
            let unit = (width - spacing * (columns - 1)) / columns
            let height = shape.heightUnits * unit
            var x = inset
            for span in shape.spans {
                let cardWidth = CGFloat(span) * unit + CGFloat(span - 1) * spacing
                frames.append(CGRect(x: x, y: y + headerHeight, width: cardWidth, height: height))
                x += cardWidth + spacing
            }
            y += headerHeight + height + rowSpacing
        }
        return frames
    }

    static func coverCenter(_ index: Int, of count: Int) -> CGPoint {
        let frame = coverFrames(count: count)[index]
        return CGPoint(x: frame.midX, y: frame.midY)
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

            let frames = Self.coverFrames(count: projects.count)
            ForEach(Array(zip(projects, frames).enumerated()), id: \.element.0.id) { index, item in
                let (project, cover) = item
                card(for: project, isCurrent: index == currentIndex, coverSize: cover.size)
                    // Bottom-aligned so the cover stays put however many lines the name takes.
                    .frame(width: cover.width, height: cover.height + Self.headerHeight, alignment: .bottom)
                    .position(x: cover.midX, y: cover.midY - Self.headerHeight / 2)
            }
        }
        .frame(width: Mock.size.width, height: Mock.size.height, alignment: .topLeading)
    }

    private func card(for project: Project, isCurrent: Bool, coverSize: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Image(systemName: isCurrent ? "checkmark.circle.fill" : "circle")
                // Wraps onto as many lines as the name needs, never truncated.
                Text(verbatim: project.name)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity, alignment: .leading)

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
            .frame(width: coverSize.width, height: coverSize.height)
        }
    }
}

/// An open project: the Settings button, its name, then the week's mosaic and rows of seven.
private struct MockProjectView: View {
    let name: String
    let photoCount: Int

    static let backButton = CGPoint(x: 50, y: 70)
    /// The gear button on the leading side of the toolbar, which opens Project Settings.
    static let settingsButton = CGPoint(x: 26, y: 40)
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

            Image(systemName: "gearshape")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 34, height: 30)
                .background(.white.opacity(0.14), in: .capsule)
                .position(Self.settingsButton)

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

/// The Project Settings sheet: Cancel and Save, the name field, and Delete Project pinned to the bottom.
private struct MockProjectSettings: View {
    let name: String
    /// Shows a text cursor after the name, as if the field is being typed in.
    var isEditing = false

    /// The sheet covers the lower part of the screen, like the app's medium-height sheet.
    private static let top: CGFloat = 190
    static let cancelButton = CGPoint(x: 30, y: top + 24)
    static let saveButton = CGPoint(x: Mock.size.width - 26, y: top + 24)
    static let nameField = CGPoint(x: Mock.size.width / 2, y: top + 78)
    static let deleteButton = CGPoint(x: Mock.size.width / 2, y: Mock.size.height - 36)

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.25)

            ZStack(alignment: .topLeading) {
                UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22)
                    .fill(Color(white: 0.11))

                Capsule()
                    .fill(.white.opacity(0.3))
                    .frame(width: 30, height: 4)
                    .position(x: Mock.size.width / 2, y: 7)

                Text("Cancel")
                    .font(.system(size: 11))
                    .position(x: Self.cancelButton.x, y: 24)
                Text("Project Settings")
                    .font(.system(size: 12, weight: .semibold))
                    .position(x: Mock.size.width / 2, y: 24)
                Text("Save")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tint)
                    .position(x: Self.saveButton.x, y: Self.saveButton.y - Self.top)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Project Name")
                        .textCase(.uppercase)
                        .font(.system(size: 8))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 8)
                    HStack(spacing: 1) {
                        Text(verbatim: name)
                        if isEditing {
                            Rectangle()
                                .fill(.tint)
                                .frame(width: 1.5, height: 13)
                        }
                    }
                    .font(.system(size: 11))
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                    .background(.white.opacity(0.1), in: .rect(cornerRadius: 8))
                }
                .padding(.horizontal, 12)
                .offset(y: 50)

                Label("Delete Project", systemImage: "trash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.red)
                    .frame(width: Mock.size.width - 28, height: 32)
                    .background(.red.opacity(0.18), in: .capsule)
                    .position(x: Self.deleteButton.x, y: Self.deleteButton.y - Self.top)
            }
            .frame(width: Mock.size.width, height: Mock.size.height - Self.top)
            .offset(y: Self.top)
        }
        .frame(width: Mock.size.width, height: Mock.size.height)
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

#Preview("Tutorial") {
    ZStack {
        CelestialBackground()
            .ignoresSafeArea()
        TutorialView {}
    }
}
