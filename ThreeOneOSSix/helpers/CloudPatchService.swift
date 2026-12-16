import CryptoKit
import Foundation
import UIKit

enum CloudPatchError: LocalizedError {
    case notAuthenticated
    case serverError(Int, String?)
    case networkError(Error)
    case invalidResponse
    case patchNotFound(String)
    case signingFailed

    var errorDescription: String? {
        switch self {
        case .notAuthenticated: return "Authentication required."
        case .serverError(let code, let detail): return detail ?? "Server error (\(code))."
        case .networkError(let err): return "Network error: \(err.localizedDescription)"
        case .invalidResponse: return "Invalid server response."
        case .patchNotFound(let name): return "Patch not found: \(name)"
        case .signingFailed: return "Request signing failed."
        }
    }
}

struct CloudPatchFeature: Identifiable, Codable {
    let id: String
    let name: String
    let file: String?
    let files: [String: String]?

    func filename(for variant: FFGameVariant) -> String? {
        if let files = files {
            switch variant {
            case .ffmax: return files["ffmax"]
            case .ffth: return files["ffth"]
            }
        }
        return file
    }
}

struct CloudCatalogResponse: Codable {
    let status: String
    let features: [CloudPatchFeature]
    let safe_status: Bool?
}

final class CloudPatchService {
    static let shared = CloudPatchService()

    private let baseURL = SecureNetworkConfig.baseURL
    private let session = SecureNetworkConfig.cloudSession

    private static let patchCacheGeneration = 2
    private static let patchCacheGenerationKey = "cloud_patch_cache_generation"

    private init() {
        let storedGen = UserDefaults.standard.integer(forKey: Self.patchCacheGenerationKey)
        if storedGen != Self.patchCacheGeneration {
            clearCache()
            UserDefaults.standard.set(Self.patchCacheGeneration, forKey: Self.patchCacheGenerationKey)
            log("cloud: flushed stale patch cache (gen \(storedGen) -> \(Self.patchCacheGeneration))")
        }
    }

    // MARK: - Catalog

    private(set) var isSafe: Bool = true
    private var cachedCatalog: CloudCatalogResponse?
    private var catalogFetchTime: Date?

    func fetchCatalog(forceRefresh: Bool = false) async throws -> [CloudPatchFeature] {
        if !forceRefresh,
           let cached = cachedCatalog,
           let fetchTime = catalogFetchTime,
           Date().timeIntervalSince(fetchTime) < 120 {
            log("cloud: catalog cache hit (\(cached.features.count) features, age \(Int(Date().timeIntervalSince(fetchTime)))s)")
            return cached.features
        }

        guard let url = URL(string: "\(baseURL)/api/v2/patches/catalog") else {
            throw CloudPatchError.invalidResponse
        }

        log("cloud: fetching catalog from server...")
        let start = CFAbsoluteTimeGetCurrent()
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: URLRequest(url: url))
        } catch {
            log("cloud: catalog fetch failed — \(error.localizedDescription)")
            throw CloudPatchError.networkError(error)
        }

        guard let http = response as? HTTPURLResponse else {
            log("cloud: catalog fetch — invalid response")
            throw CloudPatchError.invalidResponse
        }

        guard http.statusCode == 200 else {
            log("cloud: catalog fetch — HTTP \(http.statusCode)")
            throw CloudPatchError.serverError(http.statusCode, parseErrorDetail(data))
        }

        let catalog = try JSONDecoder().decode(CloudCatalogResponse.self, from: data)
        cachedCatalog = catalog
        catalogFetchTime = Date()
        isSafe = catalog.safe_status ?? true
        let elapsed = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)
        log("cloud: catalog loaded — \(catalog.features.count) features, \(data.count) bytes, \(elapsed)ms")
        return catalog.features
    }

    // MARK: - Patch Fetch

    func fetchPatch(featureID: String, forceRefresh: Bool = false) async throws -> Data {
        if !forceRefresh, let cached = cachedPatchData(featureID: featureID) {
            log("cloud: patch \(featureID) — cache hit (\(cached.count) bytes)")
            return cached
        }

        guard let token = ByteAuthService.shared.authToken else {
            log("cloud: patch \(featureID) — not authenticated")
            throw CloudPatchError.notAuthenticated
        }

        let deviceHash = deviceIdentifier()
        let timestamp = Int(Date().timeIntervalSince1970)
        let message = "\(featureID):\(deviceHash):\(timestamp)"

        guard let signature = SecureNetworkConfig.hmacSHA256(message: message) else {
            throw CloudPatchError.signingFailed
        }

        guard let url = URL(string: "\(baseURL)/api/v2/patches/fetch") else {
            throw CloudPatchError.invalidResponse
        }

        let body: [String: Any] = [
            "feature_name": featureID,
            "token": token,
            "device_hash": deviceHash,
            "timestamp": timestamp,
            "signature": signature,
            "app_version": appVersion()
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        log("cloud: fetching patch \(featureID) from server...")
        let start = CFAbsoluteTimeGetCurrent()
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            log("cloud: patch \(featureID) — network error: \(error.localizedDescription)")
            throw CloudPatchError.networkError(error)
        }

        guard let http = response as? HTTPURLResponse else {
            log("cloud: patch \(featureID) — invalid response")
            throw CloudPatchError.invalidResponse
        }

        let elapsed = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)

        switch http.statusCode {
        case 200:
            break
        case 401:
            log("cloud: patch \(featureID) — auth rejected (\(elapsed)ms)")
            throw CloudPatchError.notAuthenticated
        case 404:
            log("cloud: patch \(featureID) — not found on server (\(elapsed)ms)")
            throw CloudPatchError.patchNotFound(featureID)
        default:
            let detail = parseErrorDetail(data)
            log("cloud: patch \(featureID) — HTTP \(http.statusCode): \(detail ?? "no detail") (\(elapsed)ms)")
            throw CloudPatchError.serverError(http.statusCode, detail)
        }

        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let patchB64 = json["patch_data"] as? String,
           let patchData = Data(base64Encoded: patchB64) {
            cachePatchData(featureID: featureID, data: patchData)
            evictCacheIfNeeded()
            log("cloud: patch \(featureID) — downloaded \(patchData.count) bytes (\(elapsed)ms)")
            return patchData
        }

        if data.count > 16 {
            cachePatchData(featureID: featureID, data: data)
            evictCacheIfNeeded()
            log("cloud: patch \(featureID) — downloaded raw \(data.count) bytes (\(elapsed)ms)")
            return data
        }

        log("cloud: patch \(featureID) — empty response (\(elapsed)ms)")
        throw CloudPatchError.patchNotFound(featureID)
    }

    // MARK: - Cache

    private var cacheDir: URL? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = caches.appendingPathComponent("CloudPatches", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func cachedPatchData(featureID: String) -> Data? {
        guard let dir = cacheDir else { return nil }
        let file = dir.appendingPathComponent("\(featureID).3105")
        let hashFile = dir.appendingPathComponent("\(featureID).sha256")
        guard let data = try? Data(contentsOf: file) else { return nil }
        if let storedHash = try? String(contentsOf: hashFile, encoding: .utf8) {
            let computed = sha256Hex(data)
            if computed != storedHash {
                try? FileManager.default.removeItem(at: file)
                try? FileManager.default.removeItem(at: hashFile)
                return nil
            }
        }
        return data
    }

    private func cachePatchData(featureID: String, data: Data) {
        guard let dir = cacheDir else { return }
        let file = dir.appendingPathComponent("\(featureID).3105")
        let hashFile = dir.appendingPathComponent("\(featureID).sha256")
        try? data.write(to: file, options: .atomic)
        try? sha256Hex(data).write(to: hashFile, atomically: true, encoding: .utf8)
    }

    private func sha256Hex(_ data: Data) -> String {
        SecureNetworkConfig.sha256Hex(data)
    }

    private static let maxCacheBytes: UInt64 = 50 * 1024 * 1024

    func clearCache() {
        guard let dir = cacheDir else { return }
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        cachedCatalog = nil
        catalogFetchTime = nil
        log("cloud: patch cache cleared")
    }

    private func evictCacheIfNeeded() {
        guard let dir = cacheDir else { return }
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
        ) else { return }

        var entries: [(url: URL, size: UInt64, date: Date)] = []
        var total: UInt64 = 0
        for file in files where file.pathExtension == "3105" {
            let vals = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let size = UInt64(vals?.fileSize ?? 0)
            let date = vals?.contentModificationDate ?? .distantPast
            entries.append((file, size, date))
            total += size
        }

        guard total > Self.maxCacheBytes else { return }
        entries.sort { $0.date < $1.date }
        for entry in entries {
            guard total > Self.maxCacheBytes else { break }
            let hashFile = entry.url.deletingPathExtension().appendingPathExtension("sha256")
            try? fm.removeItem(at: entry.url)
            try? fm.removeItem(at: hashFile)
            total -= entry.size
        }
    }

    // MARK: - Helpers

    private func deviceIdentifier() -> String {
        ByteAuthService.shared.deviceIdentifier()
    }

    private func appVersion() -> String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1.2"
    }

    private func parseErrorDetail(_ data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["detail"] as? String ?? json["error"] as? String
    }
}
