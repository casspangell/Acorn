import ImageIO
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

/// A large, rounded preview of a project's most recent photo, used in the projects overview.
/// Shows the small grid thumbnail right away, then swaps in a sharper version.
struct ProjectCover: View {
    /// The project's latest photo, or `nil` if it has none yet.
    let photo: Photo?
    /// Loads a photo's full-size JPEG data, for the sharper version.
    var loadImageData: (Photo.ID) async -> Data? = { _ in nil }
    /// Width divided by height; the overview mosaic uses wide and tall covers as well as squares.
    var aspectRatio: CGFloat = 1

    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .aspectRatio(aspectRatio, contentMode: .fit)
            .overlay {
                if let photo {
                    Image(uiImage: image ?? photo.thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "camera")
                            .font(.largeTitle)
                        Text("No photos yet")
                            .font(.headline)
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.ultraThinMaterial)
                }
            }
            .clipShape(.rect(cornerRadius: 20))
            .accessibilityElement()
            .accessibilityLabel(accessibilityText)
            .task(id: photo?.id) {
                image = nil
                guard let id = photo?.id, let data = await loadImageData(id) else { return }
                image = await Task.detached(priority: .userInitiated) {
                    ImageDownsampler.image(from: data, maxPixelSize: 1200)
                }.value
            }
    }

    private var accessibilityText: Text {
        if let photo {
            Text("Latest photo, taken \(photo.createdAt.formatted(date: .abbreviated, time: .shortened))")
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

/// Settings for one project, opened from inside it. Currently lets the user rename the project.
struct ProjectSettingsView: View {
    let project: Project
    /// Receives the new, trimmed name when the user taps Save.
    let onRename: (String) -> Void
    /// Permanently deletes the project; called after the user confirms.
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var isConfirmingDelete = false

    init(project: Project, onRename: @escaping (String) -> Void, onDelete: @escaping () -> Void) {
        self.project = project
        self.onRename = onRename
        self.onDelete = onDelete
        _name = State(initialValue: project.name)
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
            }
            // Pinned to the very bottom of the sheet, away from everyday settings.
            .safeAreaInset(edge: .bottom) {
                Button(role: .destructive) {
                    isConfirmingDelete = true
                } label: {
                    Label("Delete Project", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(.red)
                .padding()
            }
            .navigationTitle("Project Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(trimmedName.isEmpty)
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

    private func save() {
        guard !trimmedName.isEmpty else { return }
        if trimmedName != project.name {
            onRename(trimmedName)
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
