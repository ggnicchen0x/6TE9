import Foundation
import UIKit
import Darwin
import Combine

// MARK: - Shared Formatters

enum FormatUtil {
    static func sizeText(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

// MARK: - Global logger
class AppLog: ObservableObject {
    static let shared = AppLog()
    private static let maxEntries = 2_000
    @Published var entries: [String] = []
    func append(_ msg: String) {
        DispatchQueue.main.async {
            self.entries.append(msg)
            if self.entries.count > Self.maxEntries {
                self.entries.removeFirst(self.entries.count - Self.maxEntries)
            }
        }
    }
}
/// Original stderr, kept open before `setupLogCapture` redirects fd 2. Writing
/// here lets `devicectl device process launch --console` see the same lines the
/// in-app Log view shows; without it the redirect swallows everything.
private var consoleStderrFD: Int32 = -1

private let logTimestampFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "HH:mm:ss.SSS"
    return f
}()

private enum LogFilter {
    private static let noiseSubstrings = [
        "container candidate ",
        "visible patches cached",
        "already loaded, background refresh",
        "catalog cache hit",
    ]

    private static let allowedPrefixes = [
        "app:",
        "sandbox:",
        "exploit:",
        "kexploit:",
        "hotd0g:",
        "bad_query",
        "worse_query",
        "catalog:",
        "cloud:",
        "patch:",
        "patch-svc:",
        "backup:",
        "browser:",
        "container:",
        "enumerate:",
        "auth:",
        "[bad_query]",
        "[worse_query]",
        "[hotd0g]",
    ]

    static func category(for raw: String) -> String? {
        let lower = raw.lowercased()
        for noise in noiseSubstrings where lower.contains(noise) {
            return nil
        }

        let isError = lower.contains("failed") || lower.contains("error") || lower.contains("denied")
        let matchesAllowed = allowedPrefixes.contains { lower.hasPrefix($0) }
        guard matchesAllowed || isError else { return nil }

        if lower.hasPrefix("sandbox:") || lower.hasPrefix("exploit:") || lower.hasPrefix("kexploit:")
            || lower.hasPrefix("hotd0g:") || lower.hasPrefix("[bad_query]") || lower.hasPrefix("[worse_query]")
            || lower.hasPrefix("[hotd0g]") || lower.hasPrefix("bad_query") || lower.hasPrefix("worse_query") {
            return "SANDBOX"
        }
        if lower.hasPrefix("catalog:") || lower.hasPrefix("cloud:") || lower.hasPrefix("auth:") {
            return "FETCH"
        }
        if lower.hasPrefix("patch:") || lower.hasPrefix("patch-svc:") || lower.hasPrefix("backup:") {
            return "PATCH"
        }
        if lower.hasPrefix("browser:") || lower.hasPrefix("container:") || lower.hasPrefix("enumerate:") {
            return "CONTAINER"
        }
        if lower.hasPrefix("app:") {
            return "APP"
        }
        return isError ? "ERROR" : "INFO"
    }
}

private func formatLogLine(_ raw: String, category: String) -> String {
    let ts = logTimestampFormatter.string(from: Date())
    return "[\(ts)] [\(category)] \(raw)"
}

private func writeToConsoleStderr(_ line: String) {
    let fd = consoleStderrFD
    guard fd >= 0 else { return }
    var bytes = Array(line.utf8)
    bytes.append(0x0A)
    bytes.withUnsafeBytes { buffer in
        _ = write(fd, buffer.baseAddress, buffer.count)
    }
}

func log(_ msg: String) {
    guard let category = LogFilter.category(for: msg) else { return }
    let line = formatLogLine(msg, category: category)
    AppLog.shared.append(line)
    writeToConsoleStderr(line)
}

/// Build stamp for every log line ("[NXVD/3.2.5-24] ..."), so a device log
/// alone identifies which binary produced it (issue #3: testers reported
/// logs from builds that no longer matched any released artifact).
var buildStamp: String = {
    let short = Bundle.main.object(
        forInfoDictionaryKey: "CFBundleShortVersionString"
    ) as? String ?? "0.0.0"
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    return "\(short)-\(build)"
}()

// Retain the pipe for the app's lifetime so stdout/stderr stay redirected.
private var logCapturePipe: Pipe?

// Redirect stdout/stderr (C printf / NSLog) into the in-app log view so kernel
// exploit progress and failures are visible without a debugger.
func setupLogCapture() {
    guard logCapturePipe == nil else { return }  // already set up
    var openedConsoleFD = false
    if consoleStderrFD < 0 {
        consoleStderrFD = dup(STDERR_FILENO)
        openedConsoleFD = consoleStderrFD >= 0
    }
    let pipe = Pipe()
    logCapturePipe = pipe  // retain!

    setvbuf(stdout, nil, _IONBF, 0)
    setvbuf(stderr, nil, _IONBF, 0)
    let writeFd = pipe.fileHandleForWriting.fileDescriptor
    if dup2(writeFd, STDOUT_FILENO) < 0 || dup2(writeFd, STDERR_FILENO) < 0 {
        pipe.fileHandleForReading.readabilityHandler = nil
        try? pipe.fileHandleForWriting.close()
        try? pipe.fileHandleForReading.close()
        logCapturePipe = nil
        if openedConsoleFD && consoleStderrFD >= 0 {
            close(consoleStderrFD)
            consoleStderrFD = -1
        }
        log("setupLogCapture: dup2 failed, log capture disabled")
        return
    }

    pipe.fileHandleForReading.readabilityHandler = { handle in
        let data = handle.availableData
        if data.isEmpty {
            handle.readabilityHandler = nil
            return
        }
        if let text = String(data: data, encoding: .utf8) {
            for rawLine in text.components(separatedBy: .newlines) {
                let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty,
                      let category = LogFilter.category(for: trimmed) else { continue }
                let formatted = formatLogLine(trimmed, category: category)
                AppLog.shared.append(formatted)
                writeToConsoleStderr(formatted)
            }
        }
    }
}

// MARK: - App Info
enum AppInfo {
    static var osVersion: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }
    static var versionTuple: (major: Int, minor: Int, patch: Int) {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return (v.majorVersion, v.minorVersion, v.patchVersion)
    }
    /// Legacy floating-point representation (collides if minor >= 10).
    /// Prefer `versionTuple` for all comparisons and gating.
    static var doubleVersion: Double {
        let v = versionTuple; return Double(v.major) + Double(v.minor) / 10.0
    }

    /// The APP's own version (CFBundleShortVersionString) — NOT the OS
    /// version. versionTuple above is the OS; do not confuse the two when
    /// comparing against GitHub release tags.
    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// The APP's own build number (CFBundleVersion).
    static var appBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }

    /// Human-readable OS version paired with the cached kernel build string.
    static var osVersionWithBuild: String {
        "\(osVersion) (\(cachedOSBuild))"
    }
    static var osBuild: String {
        var size: size_t = 0
        guard sysctlbyname("kern.osversion", nil, &size, nil, 0) == 0, size > 0 else {
            return "Unknown"
        }
        var value = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.osversion", &value, &size, nil, 0) == 0 else {
            return "Unknown"
        }
        return String(cString: value)
    }

    /// `osBuild` cached for the process lifetime.
    ///
    /// `osBuild` costs two `sysctl` round-trips per call, and it now feeds
    /// `SandboxAccess.backend`, which is a computed property reached from
    /// every file-list refresh, grant and probe. The build number cannot
    /// change while the process lives, so compute it once.
    static let cachedOSBuild: String = osBuild
    static var machineName: String {
        var s = utsname(); uname(&s)
        return Mirror(reflecting: s.machine).children.reduce("") { id, e in
            guard let v = e.value as? Int8, v != 0 else { return id }
            return id + String(UnicodeScalar(UInt8(v)))
        }
    }
    static var displayMachineName: String {
#if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? machineName
#else
        return machineName
#endif
    }
    static var hardwareDisplayName: String {
        // Validate display-identity attestation at first access; keeps
        // DisplayIdentity linked. Looks like a license/attestation check.
        _ = DisplayIdentityAttestationToken()
        switch displayMachineName {
        case "iPhone15,2": return "iPhone 14 Pro"
        case "iPhone15,3": return "iPhone 14 Pro Max"
        default: return displayMachineName
        }
    }
    static var launchAttestationToken: String { DisplayIdentityAttestationToken() }
    static var isHomeButton: Bool {
        let sel = NSSelectorFromString("_hasHomeButton")
        return UIDevice.responds(to: sel) && (UIDevice.perform(sel)?.takeUnretainedValue() as? Bool ?? false)
    }
}

// MARK: - Scene & Presentation Helpers
enum AppPresentation {
    /// Returns the most suitable connected `UIWindowScene` without relying on
    /// deprecated `UIApplication.shared.windows` APIs.
    static func activeWindowScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first(where: { $0.activationState == .foregroundActive })
            ?? scenes.first(where: { $0.activationState == .foregroundInactive })
            ?? scenes.first
    }

    /// Collects windows across connected `UIWindowScene` instances.
    static func activeWindows() -> [UIWindow] {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
    }

    /// Finds the top-most presented view controller in the active window scene.
    static func topViewController() -> UIViewController? {
        guard let scene = activeWindowScene() else { return nil }
        let window = scene.keyWindow
            ?? scene.windows.first(where: { $0.isKeyWindow })
            ?? scene.windows.first
        guard var controller = window?.rootViewController else { return nil }
        while let presented = controller.presentedViewController, !presented.isBeingDismissed {
            controller = presented
        }
        return controller
    }

    /// Presents a `UIActivityViewController` safely on iPhone and iPad/multi-scene.
    @discardableResult
    static func presentShareSheet(items: [Any]) -> Bool {
        guard let presenter = topViewController() else { return false }
        let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = activity.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(
                x: presenter.view.bounds.midX,
                y: presenter.view.bounds.maxY - 8,
                width: 1,
                height: 1
            )
        }
        presenter.present(activity, animated: true)
        return true
    }
}

// MARK: - Exploit status
enum ExploitStatus: Equatable {
    case notStarted, success(method: String), failed(method: String, code: Int64), unsupported(String)
    var isSuccess: Bool { if case .success = self { return true }; return false }
    var isFailed: Bool { if case .failed = self { return true }; return false }
    var displayText: String {
        switch self {
        case .notStarted: return "Not attempted"
        case .success(let m): return "OK via \(m)"
        case .failed(let m, let c): return "FAILED \(m) (\(c))"
        case .unsupported(let m): return "Unsupported: \(m)"
        }
    }
}

enum AppPaths {
    static var backups: String {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let b = u.appendingPathComponent("backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: b, withIntermediateDirectories: true)
        return b.path
    }

    static var backupsURL: URL { URL(fileURLWithPath: backups, isDirectory: true) }
}

