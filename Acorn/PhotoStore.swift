import SwiftData
import SwiftUI
import UIKit

/// A named collection of photos (for example, one subject photographed every day).
nonisolated struct Project: Identifiable, Codable, Sendable, Equatable {
    let id: UUID
    var name: String
    let createdAt: Date
    /// Milestones already celebrated, so deleting and re-adding photos doesn't repeat them.
    var hasCelebratedFirstPhoto = false
    /// The highest week milestone (7 photos = 1 week) already celebrated.
    var celebratedWeekCount = 0
}

/// A photo as shown in the app: its small thumbnail is kept in memory, and the full-size
/// image is loaded from SwiftData only when needed (see `PhotoStore.imageData(for:)`).
nonisolated struct Photo: Identifiable, Sendable {
    let id: UUID
    let createdAt: Date
    let thumbnail: UIImage
    /// The project the photo belongs to, or `nil` for a photo taken before projects existed
    /// that hasn't been assigned to one yet.
    let projectID: Project.ID?
}

/// Keeps the app's projects and photo thumbnails in memory for the UI, and saves everything
/// with SwiftData (through `PhotoDatabase`, which runs in the background).
///
/// Changes show up in the UI immediately; the matching database writes run one after another
/// in the order they were made.
@Observable
@MainActor
final class PhotoStore {
    /// Projects in the order they were created.
    private(set) var projects: [Project] = []
    /// Photos from every project, sorted newest first.
    private(set) var photos: [Photo] = []
    /// Custom cover images chosen in project settings. Projects without one use their first photo.
    private(set) var coverImages: [Project.ID: UIImage] = [:]
    /// Whether `load()` has finished (so an empty store really means there's nothing saved).
    private(set) var hasLoaded = false

    private let database: PhotoDatabase?
    /// The most recent database write; each new write waits for it, keeping them in order.
    private var lastWrite: Task<Void, Never>?

    /// The longest side, in pixels, that custom cover images are stored at.
    private nonisolated static let coverPixelSize = 1600

    private nonisolated static let thumbnailSize = CGSize(width: 300, height: 300)

    init() {
        do {
            let container = try ModelContainer(for: ProjectRecord.self, PhotoRecord.self)
            database = PhotoDatabase(modelContainer: container)
        } catch {
            // Without a database the app still runs, but nothing is saved.
            print("Couldn't open the photo database: \(error)")
            database = nil
        }
    }

    // MARK: - Queries

    /// The photos in `projectID`, newest first.
    func photos(in projectID: Project.ID) -> [Photo] {
        photos.filter { $0.projectID == projectID }
    }

    /// Photos taken before projects existed that haven't been assigned to a project yet.
    var unassignedPhotos: [Photo] {
        photos.filter { $0.projectID == nil }
    }

    func project(withID id: Project.ID?) -> Project? {
        projects.first { $0.id == id }
    }

    /// The photo used as a project's cover when no custom image is set: its first (oldest) photo.
    func defaultCoverPhoto(for projectID: Project.ID) -> Photo? {
        photos(in: projectID).last
    }

    /// The full-size JPEG data for a photo, once any pending saves have finished.
    func imageData(for id: Photo.ID) async -> Data? {
        await imageDataLoader()(id)
    }

    /// A loader for full-size photo data that can be used off the main actor (e.g. while
    /// making a video). It waits for any saves made before it was created.
    func imageDataLoader() -> @Sendable (Photo.ID) async -> Data? {
        let pendingWrite = lastWrite
        let database = database
        return { id in
            await pendingWrite?.value
            return await database?.imageData(for: id)
        }
    }

    // MARK: - Loading

    /// Imports any photos saved by older versions of the app, then loads every project and
    /// photo thumbnail from SwiftData.
    func load() async {
        defer { hasLoaded = true }
        guard let database else { return }

        do {
            try await database.importLegacyFiles(
                photosDirectory: URL.documentsDirectory.appending(path: "Photos", directoryHint: .isDirectory),
                projectsFile: URL.documentsDirectory.appending(path: "projects.json")
            )
        } catch {
            print("Couldn't import older photos: \(error)")
        }

        do {
            let (projects, summaries) = try await database.loadAll()
            // Decode thumbnails off the main thread.
            let photos = await Task.detached(priority: .userInitiated) {
                summaries.compactMap { summary -> Photo? in
                    guard let thumbnail = UIImage(data: summary.thumbnailData) else { return nil }
                    return Photo(id: summary.id, createdAt: summary.createdAt, thumbnail: thumbnail, projectID: summary.projectID)
                }
            }.value
            self.projects = projects
            self.photos = photos
        } catch {
            print("Couldn't load photos: \(error)")
        }

        do {
            let coverData = try await database.loadCoverImages()
            coverImages = await Task.detached(priority: .userInitiated) {
                coverData.compactMapValues { ImageDownsampler.image(from: $0, maxPixelSize: Self.coverPixelSize) }
            }.value
        } catch {
            print("Couldn't load cover images: \(error)")
        }
    }

    // MARK: - Projects

    /// Creates a new, empty project.
    @discardableResult
    func createProject(named name: String) -> Project {
        let project = Project(id: UUID(), name: name, createdAt: .now)
        projects.append(project)
        write { try await $0.insertProject(project) }
        return project
    }

    /// Permanently deletes a project and all of its photos.
    func deleteProject(_ id: Project.ID) {
        photos.removeAll { $0.projectID == id }
        projects.removeAll { $0.id == id }
        coverImages[id] = nil
        write { try await $0.deleteProject(id: id) }
    }

    /// Makes changes to a project and saves them.
    func updateProject(_ id: Project.ID, _ change: (inout Project) -> Void) {
        guard let index = projects.firstIndex(where: { $0.id == id }) else { return }
        change(&projects[index])
        let project = projects[index]
        write { try await $0.updateProject(project) }
    }

    /// Sets a project's custom cover image, or with `nil` goes back to using its first photo.
    func setCoverImage(_ image: UIImage?, for projectID: Project.ID) async {
        guard let image else {
            coverImages[projectID] = nil
            write { try await $0.setCoverImage(nil, for: projectID) }
            return
        }
        // Shrink and encode off the main thread; covers never need to be full size.
        let prepared = await Task.detached(priority: .userInitiated) { () -> (UIImage, Data)? in
            guard let data = image.jpegData(compressionQuality: 0.9),
                  let small = ImageDownsampler.image(from: data, maxPixelSize: Self.coverPixelSize),
                  let smallData = small.jpegData(compressionQuality: 0.85) else { return nil }
            return (small, smallData)
        }.value
        guard let (cover, data) = prepared else { return }
        coverImages[projectID] = cover
        write { try await $0.setCoverImage(data, for: projectID) }
    }

    /// Moves every unassigned photo into `projectID`.
    func assignUnassignedPhotos(to projectID: Project.ID) {
        photos = photos.map { photo in
            guard photo.projectID == nil else { return photo }
            return Photo(id: photo.id, createdAt: photo.createdAt, thumbnail: photo.thumbnail, projectID: projectID)
        }
        write { try await $0.assignUnassignedPhotos(to: projectID) }

        // Don't celebrate milestones the project has already passed.
        let count = photos(in: projectID).count
        updateProject(projectID) { project in
            project.hasCelebratedFirstPhoto = project.hasCelebratedFirstPhoto || count > 0
            project.celebratedWeekCount = max(project.celebratedWeekCount, count / 7)
        }
    }

    // MARK: - Photos

    /// Saves a newly captured image to `projectID` and inserts it at the front of the grid.
    func add(_ image: UIImage, to projectID: Project.ID) async {
        guard let (photo, newPhoto) = await Self.prepare(image, projectID: projectID, createdAt: .now) else { return }
        photos.insert(photo, at: 0)
        write { try await $0.insertPhoto(newPhoto, in: projectID) }
    }

    /// Replaces `old` with a newly captured image, keeping its project, date and place in the grid.
    /// Returns the new photo, or `nil` if the image couldn't be encoded (the old photo is kept).
    func replace(_ old: Photo, with image: UIImage) async -> Photo? {
        guard let (photo, newPhoto) = await Self.prepare(image, projectID: old.projectID, createdAt: old.createdAt) else {
            return nil
        }
        // Swap in place so the retake stays where the original was.
        if let index = photos.firstIndex(where: { $0.id == old.id }) {
            photos[index] = photo
        } else {
            photos.insert(photo, at: 0)
        }
        let projectID = old.projectID
        let oldID = old.id
        write { database in
            try await database.insertPhoto(newPhoto, in: projectID)
            try await database.deletePhoto(id: oldID)
        }
        return photo
    }

    /// Permanently deletes `photo` and removes it from the grid.
    func remove(_ photo: Photo) {
        photos.removeAll { $0.id == photo.id }
        let id = photo.id
        write { try await $0.deletePhoto(id: id) }
    }

    // MARK: - Helpers

    /// Queues a database write after any earlier ones.
    private func write(_ operation: @escaping @Sendable (PhotoDatabase) async throws -> Void) {
        guard let database else { return }
        let previous = lastWrite
        lastWrite = Task {
            await previous?.value
            do {
                try await operation(database)
            } catch {
                print("Couldn't save to the photo database: \(error)")
            }
        }
    }

    /// Encodes `image` as a JPEG and makes its thumbnail, off the main thread.
    private static func prepare(
        _ image: UIImage,
        projectID: Project.ID?,
        createdAt: Date
    ) async -> (Photo, PhotoDatabase.NewPhoto)? {
        await Task.detached(priority: .userInitiated) {
            guard let imageData = image.jpegData(compressionQuality: 0.9) else { return nil }
            let thumbnail = image.preparingThumbnail(of: thumbnailSize) ?? image
            let thumbnailData = thumbnail.jpegData(compressionQuality: 0.8) ?? imageData
            let id = UUID()
            return (
                Photo(id: id, createdAt: createdAt, thumbnail: thumbnail, projectID: projectID),
                PhotoDatabase.NewPhoto(id: id, createdAt: createdAt, imageData: imageData, thumbnailData: thumbnailData)
            )
        }.value
    }
}
