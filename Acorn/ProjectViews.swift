import ImageIO
import PhotosUI
import SwiftUI

/// The row above a project: its name. Tapping the name opens the project
/// (in the overview) or goes back to all projects (when the project is open).
struct ProjectHeader: View {
    let project: Project
    let isCurrent: Bool
    /// Whether this project is open, showing all of its photos.
    let isExpanded: Bool
    let isEmpty: Bool
    /// A smaller layout for the half-width cards in the projects overview.
    var isCompact = false
    let onSelect: () -> Void

    private var iconName: String {
        if isExpanded { return "chevron.backward" }
        return isCurrent ? "checkmark.circle.fill" : "circle"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Button(action: onSelect) {
                    Label {
                        Text(project.name)
                            .font(isCompact ? .headline : .title3.bold())
                            .multilineTextAlignment(.leading)
                            // Wraps onto as many lines as the name needs, never truncated.
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: iconName)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, isCompact ? 8 : 12)
                    .background(isCurrent ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.clear), in: .capsule)
                    .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                }
                .buttonStyle(.plain)
                .accessibilityHint(isExpanded ? "Shows all projects." : "Shows all photos in this project.")
                .accessibilityAddTraits(isCurrent ? .isSelected : [])

                Spacer(minLength: 4)
            }

            if isEmpty {
                Text("No photos yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
            }
        }
        .padding(.horizontal, isCompact ? 0 : 16)
        .padding(.top, isCompact ? 0 : 12)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A large, rounded preview of a project's cover, used in the projects overview: a custom
/// cover image if one was chosen, otherwise the project's first photo, or the app icon if it has none.
/// Shows the small grid thumbnail right away, then swaps in a sharper version.
struct ProjectCover: View {
    /// The project's first photo, or `nil` if it has none yet.
    let photo: Photo?
    /// A cover image chosen in project settings; shown instead of `photo` when set.
    var customImage: UIImage? = nil
    /// Loads a photo's full-size JPEG data, for the sharper version.
    var loadImageData: (Photo.ID) async -> Data? = { _ in nil }
    /// Width divided by height; the overview mosaic uses wide and tall covers as well as squares.
    var aspectRatio: CGFloat = 1

    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .aspectRatio(aspectRatio, contentMode: .fit)
            .overlay {
                if let customImage {
                    Image(uiImage: customImage)
                        .resizable()
                        .scaledToFill()
                } else if let photo {
                    Image(uiImage: image ?? photo.thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    // A new project with no photos or custom cover shows the app icon.
                    Image(.defaultProjectCover)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipShape(.rect(cornerRadius: 20))
            .accessibilityElement()
            .accessibilityLabel(accessibilityText)
            // Reruns if the custom cover is removed, so the first photo loads sharply again.
            .task(id: [photo?.id.uuidString, String(customImage == nil)]) {
                image = nil
                guard customImage == nil, let id = photo?.id, let data = await loadImageData(id) else { return }
                image = await Task.detached(priority: .userInitiated) {
                    ImageDownsampler.image(from: data, maxPixelSize: 1200)
                }.value
            }
    }

    private var accessibilityText: Text {
        if customImage != nil {
            Text("Project cover photo")
        } else if let photo {
            Text("First photo, taken \(photo.createdAt.formatted(date: .abbreviated, time: .shortened))")
        } else {
            Text("No photos yet")
        }
    }
}

/// Decodes photos at just the size they're shown (much faster than decoding them full size).
nonisolated enum ImageDownsampler {
    static func image(from data: Data, maxPixelSize: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

extension View {
    /// An alert with a text field asking for a project name. `onCreate` receives the trimmed name.
    func projectNameAlert(
        _ title: LocalizedStringKey,
        message: LocalizedStringKey,
        isPresented: Binding<Bool>,
        onCreate: @escaping (String) -> Void
    ) -> some View {
        modifier(ProjectNameAlert(title: title, message: message, isPresented: isPresented, onCreate: onCreate))
    }
}

private struct ProjectNameAlert: ViewModifier {
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    @Binding var isPresented: Bool
    let onCreate: (String) -> Void

    @State private var name = ""

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func body(content: Content) -> some View {
        content
            .alert(title, isPresented: $isPresented) {
                TextField("Project Name", text: $name)
                Button("Create") {
                    onCreate(trimmedName)
                    name = ""
                }
                .disabled(trimmedName.isEmpty)
                Button("Cancel", role: .cancel) {
                    name = ""
                }
            } message: {
                Text(message)
            }
    }
}

/// Settings for one project, opened from inside it: its name, cover photo, and deleting it.
struct ProjectSettingsView: View {
    let project: Project
    /// The project's current custom cover image, if any.
    var coverImage: UIImage? = nil
    /// The photo used as the cover when there's no custom image (the project's first photo).
    var defaultCoverPhoto: Photo? = nil
    /// Receives the new, trimmed name when the user taps Save.
    let onRename: (String) -> Void
    /// Receives the new cover image (or `nil` to go back to the first photo) when the user taps Save.
    var onChangeCover: (UIImage?) -> Void = { _ in }
    /// Permanently deletes the project; called after the user confirms.
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var isConfirmingDelete = false
    /// The cover as edited in this sheet; only saved when the user taps Save.
    @State private var editedCover: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var isLoadingCover = false
    @State private var isChoosingIcon = false
    @State private var isPickingPhoto = false

    init(
        project: Project,
        coverImage: UIImage? = nil,
        defaultCoverPhoto: Photo? = nil,
        onRename: @escaping (String) -> Void,
        onChangeCover: @escaping (UIImage?) -> Void = { _ in },
        onDelete: @escaping () -> Void
    ) {
        self.project = project
        self.coverImage = coverImage
        self.defaultCoverPhoto = defaultCoverPhoto
        self.onRename = onRename
        self.onChangeCover = onChangeCover
        self.onDelete = onDelete
        _name = State(initialValue: project.name)
        _editedCover = State(initialValue: coverImage)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Project Name") {
                    TextField("Project Name", text: $name)
                        .submitLabel(.done)
                        .onSubmit(save)
                }

                coverSection

                // Last in the list, away from everyday settings.
                Section {
                    Button(role: .destructive) {
                        isConfirmingDelete = true
                    } label: {
                        Label("Delete Project", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            // Attached here rather than to the cover row: Form rows are built lazily and
            // can be recreated, which would close a sheet presented from inside one.
            .photosPicker(isPresented: $isPickingPhoto, selection: $pickerItem, matching: .images)
            .sheet(isPresented: $isChoosingIcon) {
                IconCoverPicker { image in
                    pickerItem = nil
                    editedCover = image
                }
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task { await loadCover(from: item) }
            }
            .navigationTitle("Project Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(trimmedName.isEmpty || isLoadingCover)
                }
            }
            .alert(
                Text("Delete “\(project.name)”?"),
                isPresented: $isConfirmingDelete
            ) {
                Button("Delete", role: .destructive) {
                    dismiss()
                    onDelete()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The project and all of its photos will be permanently deleted. This cannot be undone.")
            }
        }
    }

    private var coverSection: some View {
        Section {
            HStack(spacing: 16) {
                coverPreview
                    .frame(width: 72, height: 72)
                    .clipShape(.rect(cornerRadius: 12))
                    .overlay {
                        if isLoadingCover {
                            ProgressView()
                        }
                    }
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 8) {
                    Menu {
                        Button("Photo", systemImage: "photo.on.rectangle") {
                            isPickingPhoto = true
                        }
                        Button("Icon", systemImage: "square.grid.2x2") {
                            isChoosingIcon = true
                        }
                    } label: {
                        Label(editedCover == nil ? "Create Cover Photo…" : "Change Cover Photo…", systemImage: "photo.badge.plus")
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Without this, a Form row with several buttons triggers all of them on any tap.
                .buttonStyle(.borderless)
            }
        } header: {
            Text("Cover Photo")
        } footer: {
            Text("Shown for the project on the main screen. Create one from a photo or an icon. Without one, the project's first photo is used, or the app icon until you take a photo.")
        }
    }

    @ViewBuilder
    private var coverPreview: some View {
        if let image = editedCover ?? defaultCoverPhoto?.thumbnail {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Image(.defaultProjectCover)
                .resizable()
                .scaledToFill()
        }
    }

    /// Loads the image the user picked from their library, shrunk to a sensible size.
    private func loadCover(from item: PhotosPickerItem) async {
        isLoadingCover = true
        defer { isLoadingCover = false }
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        let image = await Task.detached(priority: .userInitiated) {
            ImageDownsampler.image(from: data, maxPixelSize: 1600)
        }.value
        // Ignore a slow load if the user has since picked something else.
        guard pickerItem == item, let image else { return }
        editedCover = image
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        if trimmedName != project.name {
            onRename(trimmedName)
        }
        if editedCover !== coverImage {
            onChangeCover(editedCover)
        }
        dismiss()
    }
}

/// Asks which project photos taken before projects existed should go into.
/// It can't be dismissed without choosing, since those photos need a home.
struct AssignPhotosSheet: View {
    let projects: [Project]
    let photoCount: Int
    /// Whether "New Project…" is offered (another project may need the Unlimited Projects purchase).
    var canCreateProject = true
    let onChoose: (Project.ID) -> Void
    let onCreate: (String) -> Void

    @State private var isNamingProject = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("You have \(photoCount) photos from before projects were added. Choose the project they belong to.")
                        .foregroundStyle(.secondary)
                }

                if !projects.isEmpty {
                    Section("Your Projects") {
                        ForEach(projects) { project in
                            Button(project.name) {
                                onChoose(project.id)
                            }
                        }
                    }
                }

                if canCreateProject {
                    Section {
                        Button("New Project…", systemImage: "plus") {
                            isNamingProject = true
                        }
                    }
                }
            }
            .navigationTitle("Choose a Project")
            .navigationBarTitleDisplayMode(.inline)
        }
        .interactiveDismissDisabled()
        .projectNameAlert(
            "New Project",
            message: "Enter a name for the project.",
            isPresented: $isNamingProject,
            onCreate: onCreate
        )
    }
}

#Preview("Overview Cards") {
    let names = ["Garden", "Self Portraits", "Max the Dog", "Sunrise"]
    let sample = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 400)).image { context in
        UIColor.systemTeal.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 300, height: 400))
    }
    ScrollView {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2), spacing: 20) {
            ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                VStack(alignment: .leading, spacing: 0) {
                    ProjectHeader(
                        project: Project(id: UUID(), name: name, createdAt: .now),
                        isCurrent: index == 0, isExpanded: false, isEmpty: false, isCompact: true,
                        onSelect: {}
                    )
                    ProjectCover(photo: index == 3 ? nil : Photo(
                        id: UUID(), createdAt: .now, thumbnail: sample, projectID: nil
                    ))
                }
            }
        }
        .padding()
    }
    .background(CelestialBackground().ignoresSafeArea())
    .preferredColorScheme(.dark)
}

#Preview("Header") {
    VStack {
        ProjectHeader(
            project: Project(id: UUID(), name: "Garden", createdAt: .now),
            isCurrent: true, isExpanded: false, isEmpty: false, onSelect: {}
        )
        ProjectHeader(
            project: Project(id: UUID(), name: "Self Portraits", createdAt: .now),
            isCurrent: false, isExpanded: false, isEmpty: true, onSelect: {}
        )
        ProjectHeader(
            project: Project(id: UUID(), name: "Garden", createdAt: .now),
            isCurrent: true, isExpanded: true, isEmpty: false, onSelect: {}
        )
    }
}
