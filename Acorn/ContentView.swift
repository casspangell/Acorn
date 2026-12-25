import AVKit
import SwiftUI
import UIKit

struct ContentView: View {
    @State private var store = PhotoStore()
    @State private var purchases = PurchaseManager()
    /// Shown when + is tapped but another project needs the Unlimited Projects purchase.
    @State private var isShowingUnlock = false
    @State private var isShowingCamera = false
    @State private var isMakingVideo = false
    @State private var playbackVideo: PlaybackVideo?
    @State private var videoError: String?

    @State private var selectedPhoto: Photo?
    /// Each thumbnail's on-screen frame (global coordinates), so the detail view can expand from it.
    @State private var thumbnailFrames: [Photo.ID: CGRect] = [:]

    /// The project the Camera and Play buttons act on (saved across launches).
    @AppStorage("currentProjectID") private var currentProjectIDString = ""
    /// Asking for a name after tapping the + button.
    @State private var isNamingNewProject = false
    /// The project whose settings sheet is open.
    @State private var projectShowingSettings: Project?

    /// Set when a milestone photo is saved; the celebration starts once the camera has closed.
    @State private var pendingCelebration: Celebration?
    /// The celebration currently on screen.
    @State private var celebration: Celebration?

    /// The project whose photos are all shown; `nil` shows the overview of every project.
    @State private var expandedProjectID: Project.ID?

    /// Set once the first-launch tutorial has been finished or skipped.
    @AppStorage("hasSeenTutorial") private var hasSeenTutorial = false

    /// Gap between photos inside an open project.
    private static let photoSpacing: CGFloat = 2
    /// Gap between project cards in the overview.
    private static let overviewSpacing: CGFloat = 12
    /// The overview's width inside its padding, used to size the mosaic of project cards.
    @State private var overviewWidth: CGFloat = 0
    private let isCameraAvailable = AVCaptureDevice.default(for: .video) != nil

    /// The project the Camera and Play buttons act on; falls back to the first project.
    private var currentProject: Project? {
        store.project(withID: UUID(uuidString: currentProjectIDString)) ?? store.projects.first
    }

    private var expandedProject: Project? {
        store.project(withID: expandedProjectID)
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.projects.isEmpty {
                    ContentUnavailableView(
                        "No Projects",
                        systemImage: "camera",
                        description: Text("Tap the + button to start your first project.")
                    )
                } else {
                    ScrollView {
                        if let project = expandedProject {
                            expandedProjectGrid(for: project)
                        } else {
                            projectsOverview
                        }
                    }
                }
            }
            // A small button in the lower-left corner of the dashboard that replays the tutorial.
            .overlay(alignment: .bottomLeading) {
                if expandedProject == nil {
                    Button {
                        withAnimation(.easeInOut(duration: 0.4)) { hasSeenTutorial = false }
                    } label: {
                        Image(systemName: "questionmark")
                            .font(.footnote.weight(.semibold))
                            .frame(width: 36, height: 36)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Show Tutorial")
                    .padding()
                }
            }
            .background {
                // Paused while the camera or video covers it, to save battery.
                CelestialBackground(isPaused: isShowingCamera || playbackVideo != nil)
                    .ignoresSafeArea()
            }
            // Light text and controls so everything reads clearly on the dark sky.
            .preferredColorScheme(.dark)
            .toolbar {
                // Inside an open project: Settings on its own, on the left.
                if let project = expandedProject {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Project Settings", systemImage: "gearshape") {
                            projectShowingSettings = project
                        }
                    }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    // Inside an open project: Play and Camera, acting on that project.
                    // On the projects overview: just New Project.
                    if let project = expandedProject {
                        if isMakingVideo {
                            ProgressView()
                        } else {
                            Button("Play Video", systemImage: "play") {
                                Task { await makeAndPlayVideo() }
                            }
                            .disabled(store.photos(in: project.id).isEmpty)
                        }

                        Button("Take Photo", systemImage: "camera") {
                            isShowingCamera = true
                        }
                        #if !targetEnvironment(simulator)
                        // (The simulator opens a stand-in camera that captures placeholder images.)
                        .disabled(!isCameraAvailable)
                        #endif
                    } else {
                        Button("New Project", systemImage: "plus") {
                            if purchases.canCreateProject(existingCount: store.projects.count) {
                                isNamingNewProject = true
                            } else {
                                isShowingUnlock = true
                            }
                        }
                    }
                }
            }
            .fullScreenCover(isPresented: $isShowingCamera, onDismiss: startCelebrationIfReady) {
                // Overlay the project's most recent photo so today's can be lined up with it.
                let projectID = currentProject?.id
                CameraView(
                    previousPhoto: projectID.flatMap { store.photos(in: $0).first },
                    loadImageData: { await store.imageData(for: $0) }
                ) { image in
                    guard let projectID else { return }
                    Task {
                        await store.add(image, to: projectID)
                        queueMilestoneCelebration(for: projectID)
                    }
                }
            }
            .sheet(isPresented: $isShowingUnlock, onDismiss: {
                // Bought or restored: carry straight on to naming the new project.
                if purchases.hasUnlimitedProjects {
                    isNamingNewProject = true
                }
            }) {
                UnlockProjectsView(purchases: purchases)
            }
            .sheet(item: $projectShowingSettings) { project in
                ProjectSettingsView(
                    project: project,
                    coverImage: store.coverImages[project.id],
                    defaultCoverPhoto: store.defaultCoverPhoto(for: project.id),
                    onRename: { newName in
                        store.updateProject(project.id) { $0.name = newName }
                    },
                    onChangeCover: { image in
                        Task { await store.setCoverImage(image, for: project.id) }
                    },
                    onDelete: { deleteProject(project) }
                )
                .presentationDetents([.height(540), .large])
            }
            .projectNameAlert(
                "New Project",
                message: "Enter a name for the project.",
                isPresented: $isNamingNewProject
            ) { name in
                // Open the new project right away so its Camera button is one tap away.
                openProject(store.createProject(named: name))
            }
            // Photos taken before projects existed need to be put into a project.
            .sheet(isPresented: Binding(
                // Waits until the tutorial is out of the way.
                get: { store.hasLoaded && !store.unassignedPhotos.isEmpty && hasSeenTutorial },
                set: { _ in }
            )) {
                AssignPhotosSheet(
                    projects: store.projects,
                    photoCount: store.unassignedPhotos.count,
                    canCreateProject: purchases.canCreateProject(existingCount: store.projects.count),
                    onChoose: { projectID in
                        store.assignUnassignedPhotos(to: projectID)
                        currentProjectIDString = projectID.uuidString
                    },
                    onCreate: { name in
                        let project = store.createProject(named: name)
                        store.assignUnassignedPhotos(to: project.id)
                        currentProjectIDString = project.id.uuidString
                    }
                )
            }
            .alert(
                "Couldn't Make Video",
                isPresented: Binding(
                    get: { videoError != nil },
                    set: { if !$0 { videoError = nil } }
                ),
                presenting: videoError
            ) { _ in
                Button("OK", role: .cancel) {}
            } message: { message in
                Text(message)
            }
            .task {
                await store.load()
            }
            .task {
                await purchases.observeTransactions()
            }
        }
        // Drawn above the navigation bar so the photo can expand to the screen edges.
        .overlay {
            if let photo = selectedPhoto {
                PhotoDetailView(
                    photo: photo,
                    store: store,
                    thumbnailFrames: thumbnailFrames,
                    onSelect: { selectedPhoto = $0 },
                    onClose: { selectedPhoto = nil }
                )
            }
        }
        // The video player grows out of the center of the screen.
        .overlay {
            if let video = playbackVideo {
                VideoPlaybackView(
                    url: video.url,
                    onClose: {
                        // Delete the temporary video file once the player has closed.
                        try? FileManager.default.removeItem(at: video.url)
                        playbackVideo = nil
                    }
                )
            }
        }
        // Confetti and a congratulations note after a project's first photo and every 7th.
        .overlay {
            if let celebration {
                CelebrationView(celebration: celebration) {
                    withAnimation { self.celebration = nil }
                }
                .transition(.opacity)
            }
        }
        // A tour of every button on first launch, above everything else.
        .overlay {
            if !hasSeenTutorial {
                TutorialView {
                    withAnimation(.easeInOut(duration: 0.4)) { hasSeenTutorial = true }
                }
                .transition(.opacity)
            }
        }
    }

    /// Every project as a card showing its most recent photo. One project fills the width,
    /// two sit side by side, and more are arranged as a mosaic of rows with cards of
    /// different widths. Tapping a card opens that project.
    private var projectsOverview: some View {
        let rows = OverviewMosaic.rows(for: store.projects)
        return LazyVStack(alignment: .leading, spacing: 20) {
            ForEach(rows) { row in
                // Bottom-aligned so covers in a row line up even when one name wraps onto more lines.
                HStack(alignment: .bottom, spacing: Self.overviewSpacing) {
                    ForEach(row.cards) { card in
                        projectCard(
                            for: card.project,
                            width: row.width(of: card, in: overviewWidth, spacing: Self.overviewSpacing),
                            height: row.coverHeight(in: overviewWidth, spacing: Self.overviewSpacing)
                        )
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { overviewWidth = $0 }
        .padding(.horizontal)
        .padding(.vertical, 12)
    }

    /// One project in the overview: its name above a cover of the given size.
    private func projectCard(for project: Project, width: CGFloat, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ProjectHeader(
                project: project,
                isCurrent: project.id == currentProject?.id,
                isExpanded: false,
                isEmpty: false,
                isCompact: true,
                onSelect: { openProject(project) }
            )
            Button {
                openProject(project)
            } label: {
                ProjectCover(
                    photo: store.defaultCoverPhoto(for: project.id),
                    customImage: store.coverImages[project.id],
                    loadImageData: { await store.imageData(for: $0) },
                    aspectRatio: height > 0 ? width / height : 1
                )
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows all photos in this project.")
        }
        .frame(width: max(width, 0))
    }

    /// One open project: its header and all of its photos, seven per row.
    private func expandedProjectGrid(for project: Project) -> some View {
        let projectPhotos = store.photos(in: project.id)
        let weeks = PhotoWeeks(newestFirst: projectPhotos)
        let mosaicTiles = MosaicLayout.tiles(for: weeks.currentWeek.count)

        return LazyVStack(spacing: Self.photoSpacing) {
            ProjectHeader(
                project: project,
                isCurrent: project.id == currentProject?.id,
                isExpanded: true,
                isEmpty: projectPhotos.isEmpty,
                onSelect: closeProject
            )

            // This week's unfinished set of photos, as a mosaic of different sizes.
            if !weeks.currentWeek.isEmpty {
                MosaicLayout(photoCount: weeks.currentWeek.count, spacing: Self.photoSpacing) {
                    ForEach(Array(zip(weeks.currentWeek, mosaicTiles)), id: \.0.id) { photo, tile in
                        thumbnailButton(for: photo, isSquare: false, isLarge: tile.isLarge)
                    }
                }
            }

            // Each completed set of seven, as a row of equal squares.
            ForEach(weeks.completedWeeks) { week in
                HStack(spacing: Self.photoSpacing) {
                    ForEach(week.photos) { photo in
                        thumbnailButton(for: photo)
                    }
                }
            }
        }
    }

    /// Shows all of a project's photos and makes it the project Camera and Play use.
    private func openProject(_ project: Project) {
        currentProjectIDString = project.id.uuidString
        withAnimation(.smooth) {
            expandedProjectID = project.id
        }
    }

    /// Goes back to the overview of all projects.
    private func closeProject() {
        withAnimation(.smooth) {
            expandedProjectID = nil
        }
    }

    /// A grid thumbnail that opens the photo when tapped.
    private func thumbnailButton(for photo: Photo, isSquare: Bool = true, isLarge: Bool = false) -> some View {
        Button {
            selectedPhoto = photo
        } label: {
            PhotoThumbnail(
                photo: photo,
                isSquare: isSquare,
                isLarge: isLarge,
                loadImageData: { await store.imageData(for: $0) }
            )
                .onGeometryChange(for: CGRect.self) { proxy in
                    proxy.frame(in: .global)
                } action: { frame in
                    thumbnailFrames[photo.id] = frame
                }
        }
        .buttonStyle(.plain)
        // Hide the grid copy while the expanded copy is on screen.
        .opacity(selectedPhoto?.id == photo.id ? 0 : 1)
    }

    /// Deletes a project and its photos, choosing another current project if needed.
    private func deleteProject(_ project: Project) {
        for photo in store.photos(in: project.id) {
            thumbnailFrames[photo.id] = nil
        }
        withAnimation {
            store.deleteProject(project.id)
            if expandedProjectID == project.id {
                expandedProjectID = nil
            }
        }
        if currentProjectIDString == project.id.uuidString {
            currentProjectIDString = store.projects.first?.id.uuidString ?? ""
        }
    }

    /// After a photo is added to a project, queues a celebration if it's the project's first
    /// photo or completes a week (every 7th photo).
    private func queueMilestoneCelebration(for projectID: Project.ID) {
        guard let project = store.project(withID: projectID) else { return }
        let count = store.photos(in: projectID).count
        if count == 1 && !project.hasCelebratedFirstPhoto {
            store.updateProject(projectID) { $0.hasCelebratedFirstPhoto = true }
            pendingCelebration = .firstPhoto
        } else if count > 0, count.isMultiple(of: 7), count / 7 > project.celebratedWeekCount {
            store.updateProject(projectID) { $0.celebratedWeekCount = count / 7 }
            pendingCelebration = .weeks(count / 7)
        } else {
            return
        }
        // Saving may finish before or after the camera closes; whichever is last starts it.
        startCelebrationIfReady()
    }

    /// Shows the pending celebration once the photo is saved and the camera has closed.
    private func startCelebrationIfReady() {
        guard let pendingCelebration, !isShowingCamera else { return }
        self.pendingCelebration = nil
        withAnimation { celebration = pendingCelebration }
    }

    /// Builds a video from the current project's photos, oldest first, then presents it for playback.
    private func makeAndPlayVideo() async {
        guard let projectID = currentProject?.id else { return }
        isMakingVideo = true
        defer { isMakingVideo = false }

        // Photos are newest first, so reverse them for oldest → newest.
        let ids = Array(store.photos(in: projectID).reversed().map(\.id))
        let loadImageData = store.imageDataLoader()
        do {
            let url = try await Task.detached(priority: .userInitiated) {
                try await SlideshowMaker.makeVideo(photoCount: ids.count) { index in
                    await loadImageData(ids[index])
                }
            }.value
            playbackVideo = PlaybackVideo(url: url)
        } catch {
            videoError = error.localizedDescription
        }
    }
}

/// A generated video waiting to be shown in the player.
private struct PlaybackVideo: Identifiable {
    let url: URL
    var id: URL { url }
}

/// Full-screen player that eases out from the center of the screen, starts playing
/// immediately, and shrinks back to the center when the area around the video is tapped.
private struct VideoPlaybackView: View {
    let url: URL
    /// Called once the closing animation has finished.
    let onClose: () -> Void

    @State private var player: AVPlayer?
    /// Whether the player is at full size (true) or collapsed at the center (false).
    @State private var isExpanded = false
    /// Whether playback has reached the end, which shows the replay button.
    @State private var hasFinishedPlaying = false

    private let animation = Animation.easeInOut(duration: 0.4)

    var body: some View {
        ZStack {
            // Semi-transparent backdrop that fades in while the player grows; the grid shows through.
            Color.black
                .opacity(isExpanded ? 0.5 : 0)
                .ignoresSafeArea()
                // Tapping anywhere outside the video shrinks it away.
                .contentShape(.rect)
                .onTapGesture { close() }
                // For VoiceOver, the backdrop acts as a Close button.
                .accessibilityElement()
                .accessibilityLabel("Close Video")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { close() }

            // Sized to the video's aspect ratio so the player's own black letterboxing
            // doesn't cover the see-through backdrop.
            VideoPlayer(player: player)
                .aspectRatio(SlideshowMaker.videoSize, contentMode: .fit)
                .frame(maxHeight: .infinity)
            // Scales from the center of the screen (the default anchor).
            .scaleEffect(isExpanded ? 1 : 0.01)
            .opacity(isExpanded ? 1 : 0)

            // Kept as a sibling above the player (not an overlay on it) so the player's own
            // controls can't intercept the tap.
            if hasFinishedPlaying {
                Button("Replay", systemImage: "arrow.counterclockwise") {
                    replay()
                }
                .labelStyle(.iconOnly)
                .font(.title)
                .glassButtonStyleIfAvailable()
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .transition(.scale.combined(with: .opacity))
            }
        }
        // VoiceOver's two-finger scrub ("go back") also closes the video.
        .accessibilityAction(.escape) { close() }
        .onAppear {
            let player = AVPlayer(url: url)
            self.player = player
            player.play()
            withAnimation(animation) { isExpanded = true }
        }
        .onDisappear {
            player?.pause()
        }
        .task(id: player?.currentItem) {
            // Show the replay button each time the video reaches its end.
            guard let item = player?.currentItem else { return }
            for await _ in NotificationCenter.default.notifications(
                named: AVPlayerItem.didPlayToEndTimeNotification,
                object: item
            ) {
                withAnimation { hasFinishedPlaying = true }
            }
        }
    }

    /// Rewinds to the beginning and plays the video again.
    private func replay() {
        guard let player else { return }
        withAnimation { hasFinishedPlaying = false }
        Task {
            // Wait for the rewind to finish before playing; calling play() while a seek
            // is still in flight on a finished item can be ignored.
            await player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            player.play()
        }
    }

    /// Pauses playback and shrinks the player back into the center, then removes it.
    private func close() {
        guard isExpanded else { return }
        player?.pause()
        withAnimation(animation) {
            isExpanded = false
        } completion: {
            onClose()
        }
    }
}

/// A cropped photo tile with rounded corners. Square in the week rows; in the mosaic it fills
/// whatever size it's given.
struct PhotoThumbnail: View {
    /// Shared with the detail view so the photo opens from (and returns to) the same shape.
    static let cornerRadius: CGFloat = 6

    let photo: Photo
    var isSquare = true
    /// Big mosaic tiles load a sharper image, since the stored thumbnail would look soft.
    var isLarge = false
    var loadImageData: (Photo.ID) async -> Data? = { _ in nil }

    @State private var sharperImage: UIImage?

    var body: some View {
        tile
            .overlay {
                Image(uiImage: sharperImage ?? photo.thumbnail)
                    .resizable()
                    .scaledToFill()
            }
            .clipShape(.rect(cornerRadius: Self.cornerRadius))
            .task(id: isLarge ? photo.id : nil) {
                sharperImage = nil
                guard isLarge, let data = await loadImageData(photo.id) else { return }
                sharperImage = await Task.detached(priority: .userInitiated) {
                    ImageDownsampler.image(from: data, maxPixelSize: 900)
                }.value
            }
            .accessibilityLabel(Text("Photo from \(photo.createdAt.formatted(date: .abbreviated, time: .shortened))"))
    }

    @ViewBuilder
    private var tile: some View {
        if isSquare {
            Color.clear.aspectRatio(1, contentMode: .fit)
        } else {
            Color.clear
        }
    }
}

#if targetEnvironment(simulator)
extension UIImage {
    /// A solid, randomly colored image used in place of a camera capture on the simulator.
    static func simulatorPlaceholder(size: CGSize = CGSize(width: 1200, height: 1200)) -> UIImage {
        let color = UIColor(
            hue: .random(in: 0...1),
            saturation: .random(in: 0.5...0.9),
            brightness: .random(in: 0.6...0.95),
            alpha: 1
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }
}
#endif

#Preview {
    ContentView()
}
