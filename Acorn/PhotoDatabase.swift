import Foundation
import SwiftData
import UIKit

// MARK: - Models

/// A saved project. Deleting it deletes all of its photos.
@Model
nonisolated final class ProjectRecord {
    @Attribute(.unique) var uuid: UUID
    var name: String
    var createdAt: Date
    var hasCelebratedFirstPhoto: Bool
    var celebratedWeekCount: Int
    /// A photo the user chose as the project's cover, or `nil` to use the project's first photo.
    @Attribute(.externalStorage) var coverImageData: Data?

    @Relationship(deleteRule: .cascade, inverse: \PhotoRecord.project)
    var photos: [PhotoRecord] = []

    init(_ project: Project) {
        uuid = project.id
        name = project.name
        createdAt = project.createdAt
        hasCelebratedFirstPhoto = project.hasCelebratedFirstPhoto
        celebratedWeekCount = project.celebratedWeekCount
    }

    /// A plain copy that's safe to hand to the UI.
    var snapshot: Project {
        Project(
            id: uuid,
            name: name,
            createdAt: createdAt,
            hasCelebratedFirstPhoto: hasCelebratedFirstPhoto,
            celebratedWeekCount: celebratedWeekCount
        )
    }

    func update(from project: Project) {
        name = project.name
        hasCelebratedFirstPhoto = project.hasCelebratedFirstPhoto
        celebratedWeekCount = project.celebratedWeekCount
    }
}

/// A saved photo: the full-size JPEG plus a small thumbnail for the grid.
@Model
nonisolated final class PhotoRecord {
    @Attribute(.unique) var uuid: UUID
    var createdAt: Date
    /// Stored next to the database file rather than inside it, as recommended for large data.
    @Attribute(.externalStorage) var imageData: Data
    var thumbnailData: Data
    /// `nil` for photos imported from before projects existed that haven't been assigned yet.
    var project: ProjectRecord?

    init(uuid: UUID, createdAt: Date, imageData: Data, thumbnailData: Data, project: ProjectRecord?) {
        self.uuid = uuid
        self.createdAt = createdAt
        self.imageData = imageData
        self.thumbnailData = thumbnailData
        self.project = project
    }
}

// MARK: - Database

/// Does all SwiftData reading and writing on a background executor, so large photo data
/// never slows down the interface. Only plain value types go in and out.
@ModelActor
actor PhotoDatabase {
    /// What the UI needs to show a photo in the grid (everything except the full image).
    struct PhotoSummary: Sendable {
        let id: UUID
        let createdAt: Date
        let thumbnailData: Data
        let projectID: UUID?
    }

    /// The JPEG data saved for a new photo.
    struct NewPhoto: Sendable {
        let id: UUID
        let createdAt: Date
        let imageData: Data
        let thumbnailData: Data
    }

    // MARK: Reading

    /// All projects (oldest first) and every photo's summary (newest first).
    func loadAll() throws -> (projects: [Project], photos: [PhotoSummary]) {
        let projects = try modelContext.fetch(FetchDescriptor<ProjectRecord>(
            sortBy: [SortDescriptor(\.createdAt)]
        ))
        var photoDescriptor = FetchDescriptor<PhotoRecord>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        // Only the small columns are needed here; full images load on demand.
        photoDescriptor.propertiesToFetch = [\.uuid, \.createdAt, \.thumbnailData]
        photoDescriptor.relationshipKeyPathsForPrefetching = [\.project]
        let photos = try modelContext.fetch(photoDescriptor)

        return (
            projects.map(\.snapshot),
            photos.map {
                PhotoSummary(id: $0.uuid, createdAt: $0.createdAt, thumbnailData: $0.thumbnailData, projectID: $0.project?.uuid)
            }
        )
    }

    /// The full-size JPEG for a photo.
    func imageData(for id: UUID) -> Data? {
        try? photo(withID: id)?.imageData
    }

    /// The custom cover image data for every project that has one.
    func loadCoverImages() throws -> [UUID: Data] {
        let projects = try modelContext.fetch(FetchDescriptor<ProjectRecord>(
            predicate: #Predicate { $0.coverImageData != nil }
        ))
        var covers: [UUID: Data] = [:]
        for project in projects {
            covers[project.uuid] = project.coverImageData
        }
        return covers
    }

    // MARK: Projects

    /// Sets (or, with `nil`, removes) a project's custom cover image.
    func setCoverImage(_ data: Data?, for projectID: UUID) throws {
        guard let record = try projectRecord(withID: projectID) else { return }
        record.coverImageData = data
        try modelContext.save()
    }

    func insertProject(_ project: Project) throws {
        modelContext.insert(ProjectRecord(project))
        try modelContext.save()
    }

    func updateProject(_ project: Project) throws {
        guard let record = try projectRecord(withID: project.id) else { return }
        record.update(from: project)
        try modelContext.save()
    }

    /// Deletes the project and, through the cascade rule, all of its photos.
    func deleteProject(id: UUID) throws {
        guard let record = try projectRecord(withID: id) else { return }
        modelContext.delete(record)
        try modelContext.save()
    }

    /// Moves every photo that has no project into `projectID`.
    func assignUnassignedPhotos(to projectID: UUID) throws {
        guard let project = try projectRecord(withID: projectID) else { return }
        let unassigned = try modelContext.fetch(FetchDescriptor<PhotoRecord>(
            predicate: #Predicate { $0.project == nil }
        ))
        for photo in unassigned {
            photo.project = project
        }
        try modelContext.save()
    }

    // MARK: Photos

    func insertPhoto(_ photo: NewPhoto, in projectID: UUID?) throws {
        let project = try projectID.flatMap { try projectRecord(withID: $0) }
        modelContext.insert(PhotoRecord(
            uuid: photo.id,
            createdAt: photo.createdAt,
            imageData: photo.imageData,
            thumbnailData: photo.thumbnailData,
            project: project
        ))
        try modelContext.save()
    }

    func deletePhoto(id: UUID) throws {
        guard let record = try photo(withID: id) else { return }
        modelContext.delete(record)
        try modelContext.save()
    }

    // MARK: Importing photos saved before SwiftData

    /// Imports photos and projects saved as files by earlier versions of the app, then deletes
    /// the old files once everything is safely saved. Does nothing if there's nothing to import.
    func importLegacyFiles(photosDirectory: URL, projectsFile: URL) throws {
        let fileManager = FileManager.default
        let hasProjectsFile = fileManager.fileExists(atPath: projectsFile.path)
        guard hasProjectsFile || fileManager.fileExists(atPath: photosDirectory.path) else { return }

        let legacyProjects = (try? Data(contentsOf: projectsFile))
            .flatMap { try? JSONDecoder().decode([Project].self, from: $0) } ?? []

        // Photos without a project sit directly in the folder; the rest are in per-project folders.
        try importPhotos(in: photosDirectory, into: nil)
        for project in legacyProjects {
            // Skip any project already imported (for example, if an earlier import was interrupted).
            let record = try projectRecord(withID: project.id) ?? {
                let record = ProjectRecord(project)
                modelContext.insert(record)
                return record
            }()
            try importPhotos(in: photosDirectory.appending(path: project.id.uuidString, directoryHint: .isDirectory), into: record)
        }
        try modelContext.save()

        // Everything is in SwiftData now, so the old files can go.
        try? fileManager.removeItem(at: photosDirectory)
        try? fileManager.removeItem(at: projectsFile)
    }

    private func importPhotos(in folder: URL, into project: ProjectRecord?) throws {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.creationDateKey]
        )) ?? []

        for (index, url) in urls.enumerated() where url.pathExtension.lowercased() == "jpg" {
            guard let data = try? Data(contentsOf: url),
                  let thumbnailData = Self.thumbnailData(for: data) else { continue }
            let createdAt = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            modelContext.insert(PhotoRecord(
                uuid: UUID(),
                createdAt: createdAt,
                imageData: data,
                thumbnailData: thumbnailData,
                project: project
            ))
            // Save in batches so lots of full-size photos aren't all held in memory at once.
            if index.isMultiple(of: 20) {
                try modelContext.save()
            }
        }
    }

    // MARK: Helpers

    /// Makes the small JPEG thumbnail stored alongside each photo.
    nonisolated static func thumbnailData(for imageData: Data) -> Data? {
        UIImage(data: imageData)?
            .preparingThumbnail(of: CGSize(width: 300, height: 300))?
            .jpegData(compressionQuality: 0.8)
    }

    private func projectRecord(withID id: UUID) throws -> ProjectRecord? {
        var descriptor = FetchDescriptor<ProjectRecord>(predicate: #Predicate { $0.uuid == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    private func photo(withID id: UUID) throws -> PhotoRecord? {
        var descriptor = FetchDescriptor<PhotoRecord>(predicate: #Predicate { $0.uuid == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }
}
