import Foundation
import UIKit
import ImageIO

struct Capture: Decodable, Identifiable {
    let id: UUID
    let memo: String
}

enum CaptureError: LocalizedError {
    case configuration, image, rejected(Int)

    var errorDescription: String? {
        switch self {
        case .configuration: return "CatchReceipt 앱에서 HTTPS 서버 주소와 접속 토큰을 저장해 주세요."
        case .image: return "이미지를 불러올 수 없거나 저장 가능한 크기를 초과했어요."
        case .rejected(let code):
            return code == 401 ? "접속 토큰을 확인해 주세요." : "서버가 요청을 처리하지 못했어요 (\(code))."
        }
    }
}

struct ServerSettings: Codable {
    static let group = "group.com.catchreceipt.mobile"
    let address: String
    let token: String

    var endpoint: URL? {
        guard let url = URL(string: address),
              url.scheme?.lowercased() == "https", url.host != nil,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              token.utf8.count >= 24, token.utf8.allSatisfy({ (33...126).contains($0) }) else { return nil }
        return url.appendingPathComponent("api").appendingPathComponent("captures")
    }

    private static func file() throws -> URL {
        guard let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            throw CaptureError.configuration
        }
        return folder.appendingPathComponent("server.json")
    }

    static func load() -> Self? {
        guard let file = try? file(), let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    func save() throws {
        guard endpoint != nil else { throw CaptureError.configuration }
        try JSONEncoder().encode(self).write(to: Self.file(), options: [.atomic, .completeFileProtection])
    }
}

struct CaptureAPI {
    func list() async throws -> [Capture] {
        try JSONDecoder().decode([Capture].self, from: await request())
    }

    func image(_ id: UUID) async throws -> UIImage {
        let data = try await request(id: id, image: true)
        guard let image = UIImage(data: data) else { throw CaptureError.image }
        return image
    }

    func edit(_ id: UUID, memo: String) async throws {
        let body = try JSONEncoder().encode(["memo": memo])
        _ = try await request(id: id, method: "PATCH", type: "application/json", body: body)
    }

    func save(_ id: UUID, memo: String, jpeg: Data) async throws {
        let boundary = UUID().uuidString
        var body = Data()
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"memo\"\r\nContent-Type: text/plain; charset=UTF-8\r\n\r\n\(memo)\r\n".utf8))
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"image\"; filename=\"capture.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
        body.append(jpeg)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        _ = try await request(id: id, method: "POST", type: "multipart/form-data; boundary=\(boundary)", body: body)
    }

    static func jpeg(_ data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 4000
              ] as CFDictionary),
              let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.94),
              jpeg.count <= 16 * 1024 * 1024 else { throw CaptureError.image }
        return jpeg
    }

    private func request(id: UUID? = nil, image: Bool = false, method: String = "GET",
                         type: String? = nil, body: Data? = nil) async throws -> Data {
        guard let settings = ServerSettings.load(), var url = settings.endpoint else {
            throw CaptureError.configuration
        }
        if let id { url.appendPathComponent(id.uuidString) }
        if image { url.appendPathComponent("image") }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("Bearer \(settings.token)", forHTTPHeaderField: "Authorization")
        if let type { request.setValue(type, forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await URLSession.shared.data(for: request, delegate: RejectRedirects())
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw CaptureError.rejected(code) }
        return data
    }
}

private final class RejectRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
