import Foundation
import CryptoKit

/// Centralized network security configuration.
/// Consolidates base URL, HMAC signing, and secure URLSession setup.
enum SecureNetworkConfig {
    static let baseURL = "https://ios.byteforce.shop"

    static var secureSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.tlsMinimumSupportedProtocolVersion = .TLSv12
        config.httpAdditionalHeaders = ["Accept-Encoding": "gzip, deflate"]
        config.waitsForConnectivity = true
        config.urlCache = URLCache(memoryCapacity: 2 * 1024 * 1024, diskCapacity: 0)
        return URLSession(configuration: config)
    }()

    static var cloudSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 60
        config.tlsMinimumSupportedProtocolVersion = .TLSv12
        config.httpAdditionalHeaders = ["Accept-Encoding": "gzip, deflate"]
        config.urlCache = URLCache(memoryCapacity: 4 * 1024 * 1024, diskCapacity: 0)
        config.httpMaximumConnectionsPerHost = 6
        config.waitsForConnectivity = true
        return URLSession(configuration: config)
    }()

    // MARK: - HMAC Signing

    private static let hmacKeyData: SymmetricKey = {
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
        let decoded = encoded.map { $0 ^ mask }
        return SymmetricKey(data: decoded)
    }()

    static func hmacSHA256(message: String) -> String? {
        guard let messageData = message.data(using: .utf8) else { return nil }
        let mac = HMAC<SHA256>.authenticationCode(for: messageData, using: hmacKeyData)
        return Data(mac).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256Hex(_ input: String) -> String {
        guard let data = input.data(using: .utf8) else { return UUID().uuidString }
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
