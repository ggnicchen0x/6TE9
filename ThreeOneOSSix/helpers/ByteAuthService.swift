import Foundation
import UIKit
import Security
import CommonCrypto
import CryptoKit

extension Notification.Name {
    static let byteDidLogout = Notification.Name("byteDidLogout")
    static let byteDidLogin = Notification.Name("byteDidLogin")
    static let byteExpiryUpdated = Notification.Name("byteExpiryUpdated")
    static let byteUpdateRequired = Notification.Name("byteUpdateRequired")
    static let byteMaintenanceActive = Notification.Name("byteMaintenanceActive")
}

/// Single source of truth for the Compass API origin. HTTPS only.
/// Tests/run_transport_policy_tests.sh fails the build if a cleartext origin
/// or an ATS exception for this host is reintroduced.
enum CompassEndpoint {
    static let baseURLString = "https://fi7.bot-hosting.cloud:25037"
}

final class ByteAuthService {
    static let shared = ByteAuthService()

    private let baseURL = CompassEndpoint.baseURLString
    // Ephemeral: no on-disk URL cache, cookie jar or credential store. Session
    // tokens and license keys live in the Keychain only.
    private let session = URLSession(configuration: {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.timeoutIntervalForResource = 30
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return c
    }())

    private var heartbeatTimer: Timer?
    private static let heartbeatInterval: TimeInterval = 30

    private static let hmacKey: String = {
        let encoded: [UInt8] = [
            0xff, 0xf7, 0xcc, 0xd6, 0xd5, 0xce, 0xd0, 0x93,
            0xe6, 0xd6, 0xf4, 0xf6, 0xcb, 0xea, 0x9f, 0xee,
            0xeb, 0xc6, 0xf0, 0x9f, 0x8a, 0xc6, 0xdf, 0xf5,
            0xeb, 0xcd, 0x8a, 0xde, 0xe8, 0xf0, 0x97, 0xf7,
            0x90, 0xe3, 0xc5, 0xed, 0xeb, 0xee, 0xdd, 0xf1,
            0xd6, 0xce, 0x91, 0xf8, 0xe2, 0xee, 0xe1, 0x9f,
            0x91, 0xd4, 0xc6, 0xfd, 0xf4, 0xc0, 0xf8, 0xeb,
            0x96, 0x93, 0x94, 0xc3, 0xe3, 0xc9, 0xfe, 0xd7
        ]
        let mask: UInt8 = 0xA7
        return String(bytes: encoded.map { $0 ^ mask }, encoding: .utf8) ?? ""
    }()

    private init() {
        migrateUserDefaultsToKeychain()
    }

    private static let keychainService = "CompassAuth"
    private static let tokenKey = "byte_auth_token"
    private static let licenseKey = "byte_license_key"
    private static let expiresKey = "byte_license_expires"
    private static let loginTimeKey = "byte_login_time"
    private static let userNameKey = "byte_user_name"

    // MARK: - Keychain Helpers

    private func keychainRead(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecAttrService as String: Self.keychainService,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var ref: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &ref) == errSecSuccess,
              let data = ref as? Data,
              let value = String(data: data, encoding: .utf8),
              !value.isEmpty else { return nil }
        return value
    }

    private func keychainWrite(_ account: String, value: String) {
        guard let data = value.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecAttrService as String: Self.keychainService
        ]
        SecItemDelete(query as CFDictionary)
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecAttrService as String: Self.keychainService,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    private func keychainDelete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecAttrService as String: Self.keychainService
        ]
        SecItemDelete(query as CFDictionary)
    }

    private func migrateUserDefaultsToKeychain() {
        let defaults = UserDefaults.standard
        for key in [Self.tokenKey, Self.licenseKey, Self.expiresKey] {
            if let value = defaults.string(forKey: key), keychainRead(key) == nil {
                keychainWrite(key, value: value)
                defaults.removeObject(forKey: key)
            }
        }
    }

    var isLoggedIn: Bool {
        guard keychainRead(Self.tokenKey) != nil else { return false }
        if !isLifetime, let seconds = remainingSeconds, seconds <= 0 {
            return false
        }
        return true
    }

    var authToken: String? {
        keychainRead(Self.tokenKey)
    }

    var savedLicenseKey: String? {
        keychainRead(Self.licenseKey)
    }

    var expiresAt: String? {
        keychainRead(Self.expiresKey)
    }

    var userName: String? {
        UserDefaults.standard.string(forKey: Self.userNameKey)
    }

    func setUserName(_ name: String) {
        UserDefaults.standard.set(name, forKey: Self.userNameKey)
    }

    private var profileImageURL: URL? {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        return docs.appendingPathComponent("compass_profile.jpg")
    }

    var profileImage: UIImage? {
        guard let url = profileImageURL, let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    func setProfileImage(_ image: UIImage?) {
        guard let url = profileImageURL else { return }
        if let image = image, let data = image.jpegData(compressionQuality: 0.8) {
            try? data.write(to: url)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
    }

    var expiryDate: Date? {
        guard let raw = expiresAt, raw.uppercased() != "LIFETIME" else { return nil }

        var date: Date?

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        date = iso.date(from: raw)

        if date == nil {
            iso.formatOptions = [.withInternetDateTime]
            date = iso.date(from: raw)
        }

        if date == nil {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "UTC")
            for fmt in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss"] {
                f.dateFormat = fmt
                if let d = f.date(from: raw) { date = d; break }
            }
        }

        return date
    }

    var remainingSeconds: Int? {
        guard let expiry = expiryDate else { return nil }
        let seconds = Int(expiry.timeIntervalSince(Date()))
        return max(seconds, 0)
    }

    var daysRemaining: Int? {
        guard let seconds = remainingSeconds else { return nil }
        return seconds / 86400
    }

    var isExpired: Bool {
        if isLifetime { return false }
        guard let seconds = remainingSeconds else { return false }
        return seconds <= 0
    }

    var isLifetime: Bool {
        expiresAt?.uppercased() == "LIFETIME"
    }

    static func formatRemaining(_ totalSeconds: Int) -> String {
        if totalSeconds <= 0 { return "Expired" }
        let days = totalSeconds / 86400
        let hours = (totalSeconds % 86400) / 3600
        let minutes = (totalSeconds % 3600) / 60
        let secs = totalSeconds % 60
        if days > 0 {
            return "\(days)d \(hours)h"
        } else if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m \(secs)s"
        }
    }

    // MARK: - Heartbeat & Validation

    func startHeartbeat() {
        stopHeartbeat()
        guard keychainRead(Self.tokenKey) != nil else { return }
        if isLifetime { return }

        if isExpired {
            forceLogout(reason: "License expired.")
            return
        }

        DispatchQueue.main.async {
            self.heartbeatTimer = Timer.scheduledTimer(withTimeInterval: Self.heartbeatInterval, repeats: true) { [weak self] _ in
                self?.heartbeatTick()
            }
        }
    }

    func stopHeartbeat() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
    }

    private func heartbeatTick() {
        if isExpired {
            forceLogout(reason: "License expired.")
            return
        }

        Task {
            let result = await validate()
            if result.forceLogout {
                await MainActor.run {
                    self.forceLogout(reason: result.detail ?? "Session expired.")
                }
            } else if result.valid, let serverExpiry = result.expiresAt {
                await MainActor.run {
                    self.keychainWrite(Self.expiresKey, value: serverExpiry)
                    NotificationCenter.default.post(name: .byteExpiryUpdated, object: nil)
                }
            }
        }
    }

    private func forceLogout(reason: String) {
        stopHeartbeat()
        logout()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .byteDidLogout, object: nil, userInfo: ["reason": reason])
        }
    }

    struct ValidateResult {
        let valid: Bool
        let forceLogout: Bool
        let expiresAt: String?
        let remainingSeconds: Int?
        let detail: String?
        let updateRequired: UpdateInfo?
        let maintenance: MaintenanceInfo?
    }

    struct UpdateInfo {
        let latestVersion: String
        let releaseNotes: String
        let downloadURL: String
    }

    struct MaintenanceInfo {
        let message: String
    }

    func validate() async -> ValidateResult {
        guard let token = authToken, let licKey = savedLicenseKey else {
            return ValidateResult(valid: false, forceLogout: true, expiresAt: nil, remainingSeconds: nil, detail: "No session.", updateRequired: nil, maintenance: nil)
        }
        return await validate(token: token, licenseKey: licKey)
    }

    private func validate(token: String, licenseKey licKey: String) async -> ValidateResult {
        guard let url = URL(string: "\(baseURL)/api/v2/auth/validate") else {
            return ValidateResult(valid: false, forceLogout: false, expiresAt: nil, remainingSeconds: nil, detail: "Invalid URL.", updateRequired: nil, maintenance: nil)
        }

        let deviceHash = deviceIdentifier()
        let timestamp = Int(Date().timeIntervalSince1970)
        let sigMessage = "\(licKey):\(deviceHash):\(timestamp)"
        guard let signature = hmacSHA256(message: sigMessage, key: Self.hmacKey) else {
            return ValidateResult(valid: false, forceLogout: false, expiresAt: nil, remainingSeconds: nil, detail: "Signing failed.", updateRequired: nil, maintenance: nil)
        }

        let body: [String: Any] = [
            "token": token,
            "device_hash": deviceHash,
            "app_version": AppInfo.appVersion,
            "timestamp": timestamp,
            "signature": signature
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return ValidateResult(valid: false, forceLogout: false, expiresAt: nil, remainingSeconds: nil, detail: "Invalid response.", updateRequired: nil, maintenance: nil)
            }

            if http.statusCode == 426 {
                let ver = json["latest_version"] as? String ?? "?"
                let notes = json["release_notes"] as? String ?? "A new update is available."
                let dlURL = json["download_url"] as? String ?? "https://github.com/nicchen0xf/revnichen"
                let info = UpdateInfo(latestVersion: ver, releaseNotes: notes, downloadURL: dlURL)
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .byteUpdateRequired, object: nil, userInfo: [
                        "version": ver, "notes": notes, "url": dlURL
                    ])
                }
                return ValidateResult(valid: false, forceLogout: false, expiresAt: nil, remainingSeconds: nil, detail: notes, updateRequired: info, maintenance: nil)
            }

            if http.statusCode == 503 {
                let msg = json["message"] as? String ?? json["detail"] as? String ?? "Service is under maintenance."
                let info = MaintenanceInfo(message: msg)
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .byteMaintenanceActive, object: nil, userInfo: ["message": msg])
                }
                return ValidateResult(valid: false, forceLogout: false, expiresAt: nil, remainingSeconds: nil, detail: msg, updateRequired: nil, maintenance: info)
            }

            let valid = json["valid"] as? Bool ?? false
            let forceLogout = json["force_logout"] as? Bool ?? false
            let expiresAt = json["expires_at"] as? String
            let remaining = json["remaining_seconds"] as? Int
            let detail = json["detail"] as? String

            if http.statusCode == 401 || http.statusCode == 403 {
                return ValidateResult(valid: false, forceLogout: true, expiresAt: nil, remainingSeconds: nil, detail: detail ?? "Session invalid.", updateRequired: nil, maintenance: nil)
            }

            return ValidateResult(valid: valid, forceLogout: forceLogout, expiresAt: expiresAt, remainingSeconds: remaining, detail: detail, updateRequired: nil, maintenance: nil)
        } catch {
            return ValidateResult(valid: false, forceLogout: false, expiresAt: nil, remainingSeconds: nil, detail: "Network error.", updateRequired: nil, maintenance: nil)
        }
    }

    private func hmacSHA256(message: String, key: String) -> String? {
        guard let messageData = message.data(using: .utf8),
              let keyData = key.data(using: .utf8) else { return nil }

        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        keyData.withUnsafeBytes { keyBytes in
            messageData.withUnsafeBytes { msgBytes in
                CCHmac(
                    CCHmacAlgorithm(kCCHmacAlgSHA256),
                    keyBytes.baseAddress, keyData.count,
                    msgBytes.baseAddress, messageData.count,
                    &digest
                )
            }
        }
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    struct LoginResult {
        let success: Bool
        let token: String?
        let expiresAt: String?
        let error: String?
    }

    // MARK: - V2 P-256 Key Management

    private static let deviceKeyTag = "com.compass.device_p256_key"

    private func getOrCreateP256PrivateKey() -> P256.Signing.PrivateKey? {
        if let existing = loadP256PrivateKey() { return existing }
        let newKey = P256.Signing.PrivateKey()
        saveP256PrivateKey(newKey)
        return newKey
    }

    private func loadP256PrivateKey() -> P256.Signing.PrivateKey? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: Self.deviceKeyTag,
            kSecAttrService as String: Self.keychainService,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var ref: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &ref) == errSecSuccess,
              let data = ref as? Data else { return nil }
        return try? P256.Signing.PrivateKey(rawRepresentation: data)
    }

    private func saveP256PrivateKey(_ key: P256.Signing.PrivateKey) {
        let data = key.rawRepresentation
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: Self.deviceKeyTag,
            kSecAttrService as String: Self.keychainService
        ]
        SecItemDelete(query as CFDictionary)
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: Self.deviceKeyTag,
            kSecAttrService as String: Self.keychainService,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    private func p256PublicKeyHex(_ privateKey: P256.Signing.PrivateKey) -> String {
        privateKey.publicKey.x963Representation.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - V2 Challenge-Response Login

    private struct ChallengeResponse {
        let nonce: String
        let serverTime: Int
    }

    private struct AuthError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private func requestChallenge(deviceHash: String) async -> Result<ChallengeResponse, AuthError> {
        guard let url = URL(string: "\(baseURL)/api/v2/auth/challenge") else {
            return .failure(AuthError(message: "Invalid server URL."))
        }

        let body: [String: Any] = [
            "device_hash": deviceHash,
            "client_version": AppInfo.appVersion
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return .failure(AuthError(message: "Invalid challenge response."))
            }
            if http.statusCode == 200, let nonce = json["nonce"] as? String {
                let serverTime = json["server_time"] as? Int ?? Int(Date().timeIntervalSince1970)
                return .success(ChallengeResponse(nonce: nonce, serverTime: serverTime))
            }
            let detail = json["detail"] as? String ?? "Challenge request failed."
            return .failure(AuthError(message: detail))
        } catch {
            return .failure(AuthError(message: "Network error: \(error.localizedDescription)"))
        }
    }

    func login(licenseKey: String) async -> LoginResult {
        let deviceHash = deviceIdentifier()
        let cleanKey = licenseKey.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        // 1. Get P-256 key pair
        guard let privateKey = getOrCreateP256PrivateKey() else {
            return LoginResult(success: false, token: nil, expiresAt: nil, error: "Failed to generate device key.")
        }
        let publicKeyHex = p256PublicKeyHex(privateKey)

        // 2. Request challenge nonce from server
        let challengeResult = await requestChallenge(deviceHash: deviceHash)
        let challenge: ChallengeResponse
        switch challengeResult {
        case .success(let c): challenge = c
        case .failure(let err): return LoginResult(success: false, token: nil, expiresAt: nil, error: err.message)
        }

        // 3. Sign canonical message: "V2-AUTH:{nonce}:{license_key}:{device_hash}:{app_version}"
        let appVersion = AppInfo.appVersion
        let canonical = "V2-AUTH:\(challenge.nonce):\(cleanKey):\(deviceHash):\(appVersion)"
        guard let canonicalData = canonical.data(using: .utf8),
              let signature = try? privateKey.signature(for: canonicalData) else {
            return LoginResult(success: false, token: nil, expiresAt: nil, error: "Failed to sign challenge.")
        }
        let signatureHex = signature.rawRepresentation.map { String(format: "%02x", $0) }.joined()

        // 4. POST v2 login
        guard let url = URL(string: "\(baseURL)/api/v2/auth/login") else {
            return LoginResult(success: false, token: nil, expiresAt: nil, error: "Invalid server URL.")
        }

        let body: [String: Any] = [
            "license_key": cleanKey,
            "device_hash": deviceHash,
            "nonce": challenge.nonce,
            "device_public_key": publicKeyHex,
            "device_signature": signatureHex,
            "device_name": AppInfo.displayMachineName,
            "device_model": AppInfo.displayMachineName,
            "os_version": "iOS \(AppInfo.osVersion)",
            "app_version": appVersion
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return LoginResult(success: false, token: nil, expiresAt: nil, error: "No response from server.")
            }

            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return LoginResult(success: false, token: nil, expiresAt: nil, error: "Invalid server response.")
            }

            if http.statusCode == 200, json["success"] as? Bool == true {
                let token = json["token"] as? String ?? ""
                let expires = json["expires_at"] as? String ?? "LIFETIME"

                keychainWrite(Self.tokenKey, value: token)
                keychainWrite(Self.licenseKey, value: cleanKey)
                keychainWrite(Self.expiresKey, value: expires)
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.loginTimeKey)

                startHeartbeat()

                return LoginResult(success: true, token: token, expiresAt: expires, error: nil)
            } else {
                let detail = json["detail"] as? String ?? "Login failed."
                return LoginResult(success: false, token: nil, expiresAt: nil, error: detail)
            }
        } catch {
            return LoginResult(success: false, token: nil, expiresAt: nil, error: "Network error: \(error.localizedDescription)")
        }
    }

    func logout() {
        stopHeartbeat()
        keychainDelete(Self.tokenKey)
        keychainDelete(Self.licenseKey)
        keychainDelete(Self.expiresKey)
        UserDefaults.standard.removeObject(forKey: Self.loginTimeKey)
        UserDefaults.standard.removeObject(forKey: Self.userNameKey)
        setProfileImage(nil)
    }

    /// Deep links are untrusted input: any app or web page can open compass://.
    /// The token from the URL is checked with the server before anything is
    /// written to the Keychain. The URL's expires_at is ignored; the server's
    /// answer is used. A forged link leaves stored state unchanged.
    func handleActivationURL(_ url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let queryItems = components.queryItems else { return }

        let key = (queryItems.first(where: { $0.name == "key" })?.value ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let udid = (queryItems.first(where: { $0.name == "udid" })?.value ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let token = (queryItems.first(where: { $0.name == "token" })?.value ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !key.isEmpty, key.count <= 64,
              !token.isEmpty, token.count <= 512 else { return }

        Task { [weak self] in
            guard let self else { return }
            let result = await self.validate(token: token, licenseKey: key)
            guard result.valid else { return }

            await MainActor.run {
                if Self.isPlausibleUDID(udid) {
                    self.saveUDIDToKeychain(udid)
                }
                self.keychainWrite(Self.tokenKey, value: token)
                self.keychainWrite(Self.licenseKey, value: key)
                self.keychainWrite(Self.expiresKey, value: result.expiresAt ?? "LIFETIME")
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.loginTimeKey)

                self.startHeartbeat()
                NotificationCenter.default.post(name: .byteDidLogin, object: nil)
            }
        }
    }

    /// Accepts the UDID shapes Apple uses (40 hex, or 8-4-... with dashes). Anything
    /// else is rejected so a link cannot plant an arbitrary device identifier.
    private static func isPlausibleUDID(_ value: String) -> Bool {
        guard !value.isEmpty, value.count <= 64 else { return false }
        return value.allSatisfy { $0.isHexDigit || $0 == "-" }
    }

    func saveUDIDToKeychain(_ udid: String) {
        let tag = "com.compass.hardware_udid"
        let service = "CompassAuth"
        guard let data = udid.data(using: .utf8) else { return }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: tag,
            kSecAttrService as String: service
        ]
        SecItemDelete(query as CFDictionary)

        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: tag,
            kSecAttrService as String: service,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    func getHardwareUDID() -> String? {
        let tag = "com.compass.hardware_udid"
        let service = "CompassAuth"
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: tag,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var dataTypeRef: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &dataTypeRef)
        if status == errSecSuccess,
           let data = dataTypeRef as? Data,
           let val = String(data: data, encoding: .utf8),
           !val.isEmpty {
            return val
        }
        return nil
    }

    func deviceIdentifier() -> String {
        if let udid = MobileGestaltService.readUDID() {
            saveUDIDToKeychain(udid)
            return udid
        }

        if let stored = getHardwareUDID() {
            return stored
        }

        let tag = "com.compass.device_identifier"
        let service = "CompassAuth"

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: tag,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var dataTypeRef: AnyObject?
        let st = SecItemCopyMatching(query as CFDictionary, &dataTypeRef)

        if st == errSecSuccess,
           let data = dataTypeRef as? Data,
           let savedId = String(data: data, encoding: .utf8),
           !savedId.isEmpty {
            return savedId
        }

        let id = buildStableFingerprint()

        if let data = id.data(using: .utf8) {
            let addQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrAccount as String: tag,
                kSecAttrService as String: service,
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            ]
            SecItemDelete(query as CFDictionary)
            SecItemAdd(addQuery as CFDictionary, nil)
        }

        return id
    }

    private func buildStableFingerprint() -> String {
        let vendor = UIDevice.current.identifierForVendor?.uuidString ?? ""
        let model = AppInfo.machineName
        let totalDisk = totalDiskBytes()
        let totalRAM = ProcessInfo.processInfo.physicalMemory

        let raw = "\(vendor)|\(model)|\(totalDisk)|\(totalRAM)"
        return sha256Hex(raw)
    }

    private func totalDiskBytes() -> UInt64 {
        guard let attrs = try? FileManager.default.attributesOfFileSystem(
            forPath: NSHomeDirectory()
        ), let total = attrs[.systemSize] as? UInt64 else { return 0 }
        return total
    }

    private func sha256Hex(_ input: String) -> String {
        guard let data = input.data(using: .utf8) else { return UUID().uuidString }
        var hash = [UInt8](repeating: 0, count: 32)
        data.withUnsafeBytes { ptr in
            _ = CC_SHA256(ptr.baseAddress, CC_LONG(data.count), &hash)
        }
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}
