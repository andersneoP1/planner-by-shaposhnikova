import SwiftUI
import PhotosUI
import ImageIO
import UniformTypeIdentifiers

enum PhotoProcessor {
    static func jpeg(_ data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw DataIssue.invalid }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600,
        ]
        guard let scaled = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw DataIssue.invalid
        }
        let output = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw DataIssue.invalid
        }
        CGImageDestinationAddImage(dest, scaled, [kCGImageDestinationLossyCompressionQuality: 0.79] as CFDictionary)
        guard CGImageDestinationFinalize(dest), output.length <= 4_000_000 else { throw DataIssue.invalid }
        return output as Data
    }
}

struct PhotoFields: View {
    @Binding var photos: [AttachmentMetadata]
    @Environment(Planner.self) var app
    @State private var selection: PhotosPickerItem?
    @Binding var working: Bool
    @State private var remove: UUID?
    var body: some View {
        Section(localized("Photos")) {
            ForEach(photos) { photo in
                if let image = UIImage(data: photo.jpeg) {
                    Image(uiImage: image).resizable().scaledToFit().clipShape(.rect(cornerRadius: 12))
                        .accessibilityLabel(localized("Photos"))
                        .swipeActions { Button(localized("Delete"), role: .destructive) { remove = photo.id } }
                }
            }
            if photos.count < 8 {
                PhotosPicker(selection: $selection, matching: .images) {
                    Label(localized("Attach"), systemImage: "photo.badge.plus")
                }.disabled(working)
            }
            if working { ProgressView() }
        }.paperRow()
            .confirmationDialog(
                localized("deletePrompt"),
                isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }),
                titleVisibility: .visible, presenting: remove
            ) { id in
                Button(localized("Delete"), role: .destructive) { photos.removeAll { $0.id == id } }
            }
            .task(id: selection) {
                guard let selection else { return }
                working = true
                defer { working = false; self.selection = nil }
                do {
                    guard let data = try await selection.loadTransferable(type: Data.self) else {
                        throw DataIssue.invalid
                    }
                    let bytes = try await Task.detached { try PhotoProcessor.jpeg(data) }.value
                    if !Task.isCancelled { photos.append(AttachmentMetadata(jpeg: bytes)) }
                } catch { app.issue = localized("photoError") }
            }
    }
}
