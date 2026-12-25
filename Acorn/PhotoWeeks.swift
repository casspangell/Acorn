import Foundation

/// Splits a project's photos into sets of seven ("weeks"), counting from the oldest photo.
/// The newest photos that don't yet make a full set of seven form the current week.
nonisolated struct PhotoWeeks {
    /// A completed set of seven photos, newest first.
    struct Week: Identifiable {
        let photos: [Photo]
        /// Identified by its oldest photo, which stays the same as newer photos are added.
        let id: Photo.ID
    }

    static let photosPerWeek = 7

    /// The current, unfinished week (0–6 photos), newest first.
    let currentWeek: [Photo]
    /// Completed weeks, newest week first.
    let completedWeeks: [Week]

    init(newestFirst photos: [Photo]) {
        let currentCount = photos.count % Self.photosPerWeek
        currentWeek = Array(photos.prefix(currentCount))
        completedWeeks = stride(from: currentCount, to: photos.count, by: Self.photosPerWeek).compactMap { start in
            let week = Array(photos[start..<min(start + Self.photosPerWeek, photos.count)])
            guard let oldest = week.last else { return nil }
            return Week(photos: week, id: oldest.id)
        }
    }
}
