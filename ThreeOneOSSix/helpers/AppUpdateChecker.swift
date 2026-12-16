import Foundation
import Security

enum AppUpdateChecker {
    struct Offer: Identifiable {
        let id = UUID()
        let version: String
        let url: URL
    }

    struct ServerStatus {
        let appStatus: String
        let maintenanceMessage: String
        let latestVersion: String
        let forceUpdate: Bool
        let releaseNotes: String
        let downloadURL: URL

        var isMaintenance: Bool { appStatus == "PAUSED" }
        var isUpdateRequired: Bool {
            let local = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
            return AppUpdateChecker.isNewer(latestVersion, than: local)
        }
    }

    enum CheckOutcome {
        case upToDate
        case updateAvailable(Offer)
        case maintenance(String)
        case failure(FailureReason)
    }

    enum FailureReason: Equatable {
        case offline
        case httpStatus(Int)
        case badResponse
        case other(String)

        var localizationKey: String {
            switch self {
            case .offline: return "update.failure.offline"
            case .httpStatus: return "update.failure.http"
            case .badResponse: return "update.failure.bad_response"
            case .other: return "update.failure.other"
            }
        }
    }

    private static let statusURL = "https://ios.byteforce.shop/api/v2/auth/version-check"
    private static var lastCheckTime: Date?
    private static let throttleInterval: TimeInterval = 60

    private static func savedLicenseKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: "byte_license_key",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func fetchServerStatus() async -> ServerStatus? {
        var urlString = statusURL
        if let key = savedLicenseKey(), !key.isEmpty {
            let encoded = key.addingPercentEncoding(withAllowedCharacters: CharacterSet.urlQueryAllowed) ?? key
            urlString += "?license_key=\(encoded)"
        }
        guard let url = URL(string: urlString) else { return nil }

        do {
            let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url))
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return nil
            }

            let appStatus = json["app_status"] as? String ?? "ACTIVE"
            let maintMsg = json["maintenance_message"] as? String ?? "Service is under maintenance."
            let localVer = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
            let latestVer = json["latest_version"] as? String ?? localVer
            let forceUpdate = json["force_update"] as? Bool ?? false
            let notes = json["release_notes"] as? String ?? ""
            let dlURL = json["download_url"] as? String ?? "https://github.com/nicchen0xf/revnichen"

            return ServerStatus(
                appStatus: appStatus,
                maintenanceMessage: maintMsg,
                latestVersion: normalize(latestVer),
                forceUpdate: forceUpdate,
                releaseNotes: notes,
                downloadURL: URL(string: dlURL) ?? URL(string: "https://github.com/nicchen0xf/revnichen")!
            )
        } catch {
            return nil
        }
    }

    static func check() async -> Offer? {
        guard let status = await fetchServerStatus() else { return nil }
        if status.isUpdateRequired {
            return Offer(version: status.latestVersion, url: status.downloadURL)
        }
        return nil
    }

    static func checkIgnoringDismissal() async -> Offer? {
        await check()
    }

    private static var lastOutcome: CheckOutcome?

    static func checkWithOutcome(force: Bool = false) async -> CheckOutcome {
        if !force, let last = lastCheckTime, Date().timeIntervalSince(last) < throttleInterval,
           let cached = lastOutcome {
            return cached
        }
        lastCheckTime = Date()
        guard let status = await fetchServerStatus() else {
            lastOutcome = .failure(.offline)
            return .failure(.offline)
        }
        let result: CheckOutcome
        if status.isMaintenance {
            result = .maintenance(status.maintenanceMessage)
        } else if status.isUpdateRequired {
            result = .updateAvailable(Offer(version: status.latestVersion, url: status.downloadURL))
        } else {
            result = .upToDate
        }
        lastOutcome = result
        return result
    }

    static func throttledForegroundCheck() async -> Offer? {
        if let last = lastCheckTime, Date().timeIntervalSince(last) < throttleInterval {
            return nil
        }
        lastCheckTime = Date()
        return await check()
    }

    static func dismiss(version: String) {}

    static func normalize(_ version: String) -> String {
        var value = version.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasPrefix("v") { value.removeFirst() }
        return value
    }

    static func isNewer(_ remote: String, than local: String) -> Bool {
        let remoteParts = numericParts(normalize(remote))
        let localParts = numericParts(normalize(local))
        let count = max(remoteParts.count, localParts.count)
        for i in 0..<count {
            let r = i < remoteParts.count ? remoteParts[i] : 0
            let l = i < localParts.count ? localParts[i] : 0
            if r != l { return r > l }
        }
        return false
    }

    private static func numericParts(_ version: String) -> [Int] {
        let core = version.split(separator: "-").first.map(String.init) ?? version
        return core.split(separator: ".").compactMap { Int($0.filter(\.isNumber)) }
    }
}
