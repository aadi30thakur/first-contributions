import Foundation

#if canImport(Photos)
import Photos
#endif
#if canImport(UIKit)
import UIKit
#endif

struct WallpaperAsset: Identifiable, Hashable {
    let title: String
    /// Bundle resource name, without extension.
    let fileName: String
    let outputName: String

    var id: String { fileName }

    var url: URL? {
        Bundle.main.url(forResource: fileName, withExtension: "png", subdirectory: "Wallpapers")
            ?? Bundle.main.url(forResource: fileName, withExtension: "png")
    }
}

/// The bundled wallpaper pack offered in Settings — same twelve images as the Android build.
enum WallpaperCatalog {
    static let all: [WallpaperAsset] = (1...12).map { index in
        let padded = String(format: "%02d", index)
        return WallpaperAsset(
            title: "Wallpaper \(padded)",
            fileName: "opendash_wallpaper_\(padded)",
            outputName: "OpenDash-Wallpaper-\(padded).png"
        )
    }

    enum SaveResult {
        case saved
        case failed(String)
    }

    /// Saves the image into the photo library, which is where a wallpaper needs to end up on
    /// iOS. Android instead writes through the system file picker; the Settings row also
    /// offers a share sheet for that.
    static func saveToPhotos(_ asset: WallpaperAsset, completion: @escaping (SaveResult) -> Void) {
        #if canImport(Photos) && canImport(UIKit)
        guard let url = asset.url, let data = try? Data(contentsOf: url), UIImage(data: data) != nil else {
            completion(.failed("Could not read \(asset.title)"))
            return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                completion(.failed("Allow photo access to save \(asset.title)"))
                return
            }
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: data, options: nil)
            } completionHandler: { success, error in
                if success {
                    completion(.saved)
                } else {
                    completion(.failed(error?.localizedDescription ?? "Could not save \(asset.title)"))
                }
            }
        }
        #else
        completion(.failed("Saving photos is not available on this platform"))
        #endif
    }

    /// Copies the bundled image into a temporary file named for sharing, so the share sheet
    /// (and "Save to Files") offers the friendly `OpenDash-Wallpaper-NN.png` name.
    static func shareableCopy(of asset: WallpaperAsset) -> URL? {
        guard let source = asset.url else { return nil }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("wallpapers", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(asset.outputName)
        if FileManager.default.fileExists(atPath: destination.path) {
            try? FileManager.default.removeItem(at: destination)
        }
        do {
            try FileManager.default.copyItem(at: source, to: destination)
            return destination
        } catch {
            DebugLog.w("WallpaperCatalog") { "copy failed: \(error.localizedDescription)" }
            return nil
        }
    }
}
