import Foundation

/// A meal photo held during review. It lives only in the app's temporary directory and is
/// never stored in SwiftData; the file is deleted when review ends.
struct MealPhoto: Identifiable, Hashable {
    let id: UUID
    let fileURL: URL
}

/// Writes and deletes draft meal photos in a dedicated temporary folder.
struct DraftPhotoStore {
    let directory: URL

    static let standard = DraftPhotoStore(
        directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("MealPhotoDrafts", isDirectory: true)
    )

    func save(_ data: Data) throws -> MealPhoto {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = UUID()
        let url = directory.appendingPathComponent("\(id.uuidString).jpg")
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return MealPhoto(id: id, fileURL: url)
    }

    func delete(_ photo: MealPhoto) {
        try? FileManager.default.removeItem(at: photo.fileURL)
    }

    /// Removes every draft photo. Called at launch to clean up after an interrupted review.
    func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    func storedFiles() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    }
}
