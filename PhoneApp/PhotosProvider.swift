import UIKit
import Photos

final class PhotosProvider {
    private let manager = PHImageManager.default()

    func authorize(_ done: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            done(status == .authorized || status == .limited)
        }
    }

    func latestIds(limit: Int) -> [String] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = limit
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var ids: [String] = []
        ids.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            ids.append(asset.localIdentifier)
        }
        return ids
    }

    /// Only photos stored on the iPhone are used (no iCloud download = no internet).
    func image(id: String, full: Bool, done: @escaping (Data?) -> Void) {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else {
            done(nil)
            return
        }
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = false
        let size = full ? CGSize(width: 1600, height: 1600) : CGSize(width: 260, height: 260)
        manager.requestImage(for: asset, targetSize: size,
                             contentMode: full ? .aspectFit : .aspectFill,
                             options: options) { image, _ in
            DispatchQueue.global(qos: .userInitiated).async {
                done(image?.jpegData(compressionQuality: full ? 0.8 : 0.6))
            }
        }
    }
}
