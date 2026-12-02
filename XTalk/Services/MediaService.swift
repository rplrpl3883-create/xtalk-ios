import Foundation

/// Media uploads and previews (contract §4.9).
///
/// Uploads are raw request bodies, not multipart: `Content-Type` must be the
/// file's MIME type. Images ≤ 6 MB, files ≤ 12 MB, voice ≤ 2 MB; daily cap
/// 150 files / 150 MB per user. The upload response `url` is
/// `/api/v1/media/<id>` (302 redirect to R2 when object storage is configured).
public final class MediaService {

    public static let shared = MediaService()

    private init() {}

    public func uploadImage(data: Data) async throws -> MediaUploadResponse {
        try await APIClient.shared.upload("media", data: data,
                                          fileName: "image.jpg",
                                          mimeType: "image/jpeg")
    }

    public func uploadAudio(data: Data, mimeType: String) async throws -> MediaUploadResponse {
        try await APIClient.shared.upload("media", data: data,
                                          fileName: "audio.m4a",
                                          mimeType: mimeType)
    }

    /// Downscaled WebP preview URL for a media id
    /// (`GET /media/{id}/preview`, ≤ 1280 px).
    public func previewURL(for mediaId: String) -> URL {
        URL(string: "\(APIClient.host)/api/v1/media/\(mediaId)/preview")!
    }

    /// Full media URL for a media id (`GET /media/{id}`).
    public func mediaURL(for mediaId: String) -> URL {
        URL(string: "\(APIClient.host)/api/v1/media/\(mediaId)")!
    }
}
