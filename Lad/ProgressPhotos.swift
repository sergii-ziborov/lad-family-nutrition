import AVFoundation
import CryptoKit
import ImageIO
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ProgressPhoto: Identifiable, Sendable {
    let id: UUID
    let date: Date
    let url: URL

    func image(maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return Self.thumbnail(source, maxPixels: maxPixels)
    }

    static func thumbnail(_ source: CGImageSource, maxPixels: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ] as CFDictionary)
    }
}

struct ProgressPhotoLibrary: Sendable {
    let ownerID: String
    var directory: @Sendable () throws -> URL = { try LocalPersonalFile.directory() }

    private func folder() throws -> URL {
        let ownerKey = SHA256.hash(data: Data(ownerID.utf8)).map { String(format: "%02x", $0) }.joined()
        return try directory().appendingPathComponent("progress-photos", isDirectory: true)
            .appendingPathComponent(ownerKey, isDirectory: true)
    }

    func list() throws -> [ProgressPhoto] {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(at: folder(), includingPropertiesForKeys: [.creationDateKey],
                                                                 options: [.skipsHiddenFiles])
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
        return try files.compactMap { url in
            guard url.pathExtension == "jpg", let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
                  let date = try url.resourceValues(forKeys: [.creationDateKey]).creationDate else { return nil }
            return ProgressPhoto(id: id, date: date, url: url)
        }.sorted { ($0.date, $0.id.uuidString) > ($1.date, $1.id.uuidString) }
    }

    func save(_ imageData: Data) throws {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let image = ProgressPhoto.thumbnail(source, maxPixels: 1600) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // Encode only the rendered pixels. Imported GPS tags and EXIF stay outside the journal.
        let jpeg = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(jpeg, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.86] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        let folder = try folder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        try (jpeg as Data).write(to: folder.appendingPathComponent(UUID().uuidString + ".jpg"),
                                 options: [.atomic, .completeFileProtection])
    }

    func remove(_ id: UUID) throws {
        try FileManager.default.removeItem(at: folder().appendingPathComponent(id.uuidString + ".jpg"))
    }
}

struct ProgressGalleryView: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.scenePhase) private var scenePhase
    let ownerID: String
    @State private var photos: [ProgressPhoto] = []
    @State private var importItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var selected: ProgressPhoto?
    @State private var loading = true
    @State private var saving = false
    @State private var failed = false
    @State private var cameraDenied = false

    private var library: ProgressPhotoLibrary { ProgressPhotoLibrary(ownerID: ownerID) }
    private var canAccess: Bool { store.state.phoneOwner?.id == ownerID && !store.protectedStateReadFailed }

    var body: some View {
        Group {
            if canAccess {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        controls
                        if loading {
                            ProgressView().frame(maxWidth: .infinity, minHeight: 180)
                        } else if photos.isEmpty {
                            ContentUnavailableView("Пока нет фотографий", systemImage: "photo.on.rectangle.angled")
                                .frame(minHeight: 200)
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 12)], spacing: 12) {
                                ForEach(photos) { photo in
                                    Button { selected = photo } label: {
                                        VStack(alignment: .leading, spacing: 7) {
                                            GeometryReader { proxy in
                                                ProgressPhotoImage(photo: photo, maxPixels: 420, fill: true)
                                                    .frame(width: proxy.size.width, height: proxy.size.height)
                                                    .clipped()
                                            }.aspectRatio(0.84, contentMode: .fit)
                                            Text(photo.date, format: .dateTime.day().month(.abbreviated).year())
                                                .font(.caption.weight(.medium))
                                                .padding([.horizontal, .bottom], 8)
                                        }.background(.white, in: RoundedRectangle(cornerRadius: 17))
                                            .clipShape(RoundedRectangle(cornerRadius: 17))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                        Label("Фотографии хранятся на этом iPhone.", systemImage: "lock")
                            .font(.caption).foregroundStyle(Palette.muted)
                    }.padding(20).foregroundStyle(Palette.ink)
                }
            } else {
                ContentUnavailableView("Галерея недоступна", systemImage: "lock")
            }
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle(L10n.text("Фотографии прогресса"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: canAccess) { if canAccess { await reload() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, canAccess { Task { await reload() } }
        }
        .onChange(of: importItem) { _, item in
            guard let item, canAccess, !saving else { return }
            saving = true
            Task {
                defer { saving = false; importItem = nil }
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    try await save(data)
                } catch { failed = true }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            ProgressCamera { data in
                showCamera = false
                guard canAccess else { return }
                guard let data else { failed = true; return }
                saving = true
                Task {
                    defer { saving = false }
                    do { try await save(data) } catch { failed = true }
                }
            } onCancel: { showCamera = false }
            .ignoresSafeArea()
        }
        .sheet(item: $selected) { photo in
            if canAccess {
                ProgressPhotoDetail(photo: photo) {
                    guard canAccess else { return }
                    let library = library
                    do {
                        try await Task.detached(priority: .userInitiated) { try library.remove(photo.id) }.value
                        selected = nil
                        await reload()
                    } catch { failed = true; selected = nil }
                }
            }
        }
        .alert("Доступ к камере выключен", isPresented: $cameraDenied) {
            Button("Настройки") {
                if let settings = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(settings) }
            }
            Button("Отмена", role: .cancel) {}
        }
        .alert("Не удалось открыть, сохранить или удалить фото", isPresented: $failed) {
            Button("Готово", role: .cancel) {}
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button {
                    Task {
                        let status = AVCaptureDevice.authorizationStatus(for: .video)
                        let allowed = status == .notDetermined
                            ? await AVCaptureDevice.requestAccess(for: .video) : status == .authorized
                        guard canAccess else { return }
                        if allowed { showCamera = true } else { cameraDenied = true }
                    }
                } label: {
                    Label("Сделать фото", systemImage: "camera")
                        .frame(maxWidth: .infinity).padding(.vertical, 7)
                }.buttonStyle(.borderedProminent)
            }
            PhotosPicker(selection: $importItem, matching: .images) {
                Label("Выбрать из Фото", systemImage: "photo")
                    .frame(maxWidth: .infinity).padding(.vertical, 7)
            }.buttonStyle(.bordered)
            if saving { ProgressView().frame(maxWidth: .infinity) }
        }.disabled(saving).tint(Palette.sage)
    }

    private func reload() async {
        let library = library
        defer { loading = false }
        do {
            let updated = try await Task.detached(priority: .userInitiated) { try library.list() }.value
            if canAccess && !Task.isCancelled { photos = updated }
        } catch { if canAccess { failed = true } }
    }

    private func save(_ data: Data) async throws {
        guard canAccess else { return }
        let library = library
        try await Task.detached(priority: .userInitiated) { try library.save(data) }.value
        await reload()
    }
}

private struct ProgressPhotoImage: View {
    let photo: ProgressPhoto
    let maxPixels: Int
    var fill = false
    @State private var image: CGImage?
    @State private var finished = false

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: fill ? .fill : .fit)
            } else {
                Rectangle().fill(Palette.paleSage).overlay {
                    if finished { Image(systemName: "photo").foregroundStyle(Palette.muted) }
                    else { ProgressView() }
                }
            }
        }.task(id: photo.id) {
            let photo = photo
            let maxPixels = maxPixels
            let updated = await Task.detached { photo.image(maxPixels: maxPixels) }.value
            guard !Task.isCancelled else { return }
            image = updated
            finished = true
        }
    }
}

private struct ProgressPhotoDetail: View {
    @Environment(\.dismiss) private var dismiss
    let photo: ProgressPhoto
    let remove: () async -> Void
    @State private var confirmsRemoval = false

    var body: some View {
        NavigationStack {
            ProgressPhotoImage(photo: photo, maxPixels: 1600)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.canvas.ignoresSafeArea())
                .navigationTitle(photo.date.formatted(.dateTime.day().month(.abbreviated).year()))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } }
                    ToolbarItem(placement: .primaryAction) {
                        Button("Удалить", systemImage: "trash", role: .destructive) { confirmsRemoval = true }
                    }
                }
                .confirmationDialog("Удалить фото?", isPresented: $confirmsRemoval, titleVisibility: .visible) {
                    Button("Удалить", role: .destructive) { Task { await remove() } }
                }
        }
    }
}

private struct ProgressCamera: UIViewControllerRepresentable {
    let onCapture: (Data?) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let camera = UIImagePickerController()
        camera.sourceType = .camera
        camera.cameraCaptureMode = .photo
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onCapture: onCapture, onCancel: onCancel) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onCapture: (Data?) -> Void
        let onCancel: () -> Void

        init(onCapture: @escaping (Data?) -> Void, onCancel: @escaping () -> Void) {
            self.onCapture = onCapture
            self.onCancel = onCancel
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onCancel() }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onCapture((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.92))
        }
    }
}
