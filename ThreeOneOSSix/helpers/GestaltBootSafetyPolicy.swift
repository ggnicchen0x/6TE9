// Ported verbatim from upstream 3106 v3.2.14 (build 43), helpers/GestaltBootSafetyPolicy.swift,
// lines 1-392. Pure policy, no file-system access. Attribution: NOTICE.md.
import Foundation
import Darwin

/// Classification used by the MobileGestalt boot-safety gate.
///
/// `identity` keys describe *what device the system thinks it is*. Writing
/// them can make boot-time drivers load for hardware that is not present.
/// `bootCapability` keys are consumed by SpringBoard / backboardd / AI
/// daemons while the device starts. `runtime` keys affect a feature after
/// boot and keep their previous behavior.
enum GestaltBootKeyClass: String, Equatable, Codable {
    case runtime
    case bootCapability
    case identity
}

enum GestaltBootDenyReason: String, Equatable, Codable {
    /// Product type / board / CPU / regulatory model / artwork container.
    case identityKey
    /// A boot capability bit on a machine that is not in the verified matrix.
    case unverifiedCapability
}

enum GestaltBootDecision: Equatable {
    case allow
    case deny(GestaltBootDenyReason)
}

/// Pure, file-system-free boot-safety policy for every MobileGestalt write.
///
/// Rules:
/// - identity keys are never writable (no exception, no confirmation);
/// - a boot capability may be turned OFF, or left ON, but never newly enabled
///   unless the exact machine is in the verified matrix;
/// - runtime keys are allowed as before.
///
/// Fail-closed: an unknown capability key or an unknown machine never gets a
/// new capability enabled. This is the guard that prevents the iOS 18.5 /
/// 27.2.1 white-apple path where a capability bit makes a boot daemon take a
/// hardware path that does not exist.
enum GestaltBootSafetyPolicy {

    // MARK: - Canonical key literals
    //
    // Single source of truth shared with GestaltKeys / MGCacheDataLayout.
    // Keep the 22-character base64 alphabet byte-exact; a typo here would
    // classify an identity key as runtime and re-open the white-apple path.

    enum IdentityKey {
        static let artwork = "oPeik/9e8lQWMszEjbPzng"
        static let productType = "h9jDsbgj7xIVeIQ8S3/X3Q"
        static let boardConfig = "oYicEKzVTz4/CxxE05pEgQ"
        static let cpuType = "5pYKlGnYYBzGvAlIU8RjEQ"
        static let modelNumber = "97JDvERpVwO+GHtthIh7hA"

        static let all: Set<String> = [
            artwork, productType, boardConfig, cpuType, modelNumber,
        ]

        /// Subset that actually changes what hardware the system boots as.
        /// `modelNumber` is regulatory metadata (not read by boot drivers),
        /// so it stays writable through the verified region path while the
        /// field editor still protects it.
        static let bootCritical: Set<String> = [
            artwork, productType, boardConfig, cpuType,
        ]
    }

    enum CapabilityKey {
        // Dynamic Island
        static let dynamicIsland = "YlEtTtHlNesRBMal1CqRaA"

        // Always-On Display family
        static let aod = "2OOJf1VhaM7NxfRok3HbWQ"
        static let aodTime = "j8/Omm6s1lsmTDFsXjsBfA"
        static let aodVibrancy = "ykpu7qyhqFweVMKtxNylWA"
        static let aodHighLuminance = "7brdL5xrEUWnlF9C0kdg5A"
        static let aodFlipbook = "aoJSd/MXk7M40NgXTM6x+g"
        static let aodFlipbookCount = "qqrspu7CpuPdZwSDxNY+Fg"

        // Liquid Glass renderer (iOS 26+)
        static let liquidGlassLowPower = "SAGvsp6O6kAQ4fEfDJpC4Q"

        // Boot-time peripherals / charging
        static let bootChime = "QHxt+hGLaBPbQJbXiUJX3w"
        static let chargeLimit = "37NVydb//GP/GrhuTN+exg"

        // Stage Manager / device class / external display
        static let stageManager = "qeaj75wk3HF4DwQ8qbIi7g"
        static let ipadApps = "9MZ5AdH43csAUajl/dU+IQ"
        static let displayPort = "CoWnN4xo783YGn4wLrUatA"

        // Apple Intelligence family
        static let appIntelligence = "A62OafQ85EJAiiqKn4agtg"
        static let audioIntelligence = "rb2tKZxlj0Gm2tBmUQSLqQ"
        static let photosCleanUp = "XNCjqOupLM/S8fNyxRNQTA"
        static let handwritingSynthesis = "YgYIIViDt1kgzyIsIV61vA"
        static let personalTranslator = "M1n2sAqf33NAOgZRGxQYBA"
        static let siriHub = "waGD2UTpntjbDXD1r3oALQ"
        static let onDeviceSiri = "O/7gbXWA5X2IRPVtDRU+bw"
        static let modelPruning = "m4xs4mhvxnAopYrApoLDMw"
        static let alwaysListening = "TusANsf9Lfe3P/9fIXXSrQ"
        static let siriOnDevice = "K/R1GfGfCkXvEhaPS2Vrng"

        // Internal / developer flags can change boot assertions.
        static let internalInstall = "EqrsVvjcYDdxHBiQmGhAWw"
        static let internalBuild = "LBJfwOEzExRxzlAnSuI7eg"
        static let internalSettings = "Oji6HRoPi7rH7HPdWVakuw"
        static let srd = "XYlJKKkj2hztRP1NWWnhlw"

        static let all: Set<String> = [
            dynamicIsland,
            aod, aodTime, aodVibrancy, aodHighLuminance, aodFlipbook, aodFlipbookCount,
            liquidGlassLowPower,
            bootChime, chargeLimit,
            stageManager, ipadApps, displayPort,
            appIntelligence, audioIntelligence, photosCleanUp,
            handwritingSynthesis, personalTranslator,
            siriHub, onDeviceSiri, modelPruning, alwaysListening, siriOnDevice,
            internalInstall, internalBuild, internalSettings, srd,
        ]
    }

    // MARK: - Classification

    static func classify(_ key: String) -> GestaltBootKeyClass {
        if IdentityKey.bootCritical.contains(key) { return .identity }
        if CapabilityKey.all.contains(key) { return .bootCapability }
        return .runtime
    }

    // MARK: - Field editor blacklist

    static let siriModeKey = "a3n5T9sFtlyQ74NEp9ESxg"
    static let deviceClassKey = "+3Uf0Pm5F8Xy7Onyvko0vA"

    /// iPadOS / Medusa CacheExtra keys other than the classified Stage Manager
    /// bit. Erosion issue #106 documents infinite respring loops for these.
    static let iPadOSExtraKeys: Set<String> = [
        "uKc7FPnEO++lVhHWHFlGbQ",
        "mG0AnH/Vy1veoqoLRAIgTA",
        "UCG5MkVahJxG1YULbbd5Bg",
        "ZYqko/XM5zD3XBfN5RmaXA",
        "nVh/gwNpy7Jv1NOk00CMrw",
    ]

    /// RF calibration keys (WSKU, antenna SKU, baseband SKU) and non-cache
    /// keys that trip iOS 27's boot-time cache validation when injected.
    static let radioAndNonCacheKeys: Set<String> = [
        "gD8SNRcHQeIxCAvsp+2vjA",
        "sFTm4FEVKVfdZ0ChdwQY1g",
        "91LyMcx4z1w3SGVeqteMnA",
        "zHeENZu+wbg7PUprwNwBWg", // non-cache RegionInfo (field/import only)
        "0L5PkT61qoH1b/B1USWqjQ",
    ]

    static let hardFieldDeniedKeys: Set<String> = Set([
        siriModeKey,
        deviceClassKey,
        CapabilityKey.internalInstall,
        CapabilityKey.internalBuild,
        CapabilityKey.internalSettings,
        CapabilityKey.srd,
    ])
        .union(iPadOSExtraKeys)

    /// Literal CacheData slot keys that must never be injected or edited as
    /// CacheExtra values. Boot-capability slots are handled by `decide` below.
    static let cacheDataSlotOnlyKeys: Set<String> = [
        "iyfxmLogGVIaH7aEgqwcIA", "4snMZS8LJkSctKypt2m+xA", "hiHut/WR+B9Lx/vd0WyeNg",
        "aVL5GE3tx0LSCI/ErfrJGA", "X6NGcYcvHmbqlR8hLXASJA", "/EVOCjM/Nmb2roP5ebtEFA",
        "gQDt76Te0SPw7N8oTLrBFw", "4fh9efw4o1yaFqkXNCXoeA", "HCzWusHQwZDea6nNhaKndw",
        "6IejgN+1Fmu5/QrZFOIeNw", "yhHcB0iH0d1XzPO/CFd3ow", "CwvKxM2cEogD3p+HYgaW0Q",
        "cT44WE1EohiwRzhsZ8xEsw", "yZf3GTRMGTuwSV/lD7Cagw", "P4ZJVy/zYuLy4ejRKP+0DA",
        "bGUN8lS6sYzy3xhePubp8A", "Bim3FC83Te8QX1kfSpqYKQ", "dI30ovtFUIeLioNQKDMbGQ",
        "m9ORTKMgu9A+zF+A61Zz5A", "Lcu6Zck+C/+AMO8qULacDw", "JkZlE8z9YwHjE1hnbMhcgA",
        "SjQQ07G8UacM7E69G7dPbg", "YlK+0xmxNWhNn/+r8SM8kA", "1eBwtCIwbIDdC80wiyzfow",
        "lyJZrSDc8J8eQ5Zb7A1Rvw", "V9pLLbPQhyb75bbdTioZVw", "green-tea", "not-green-tea", "wapi",
    ]

    /// Hard identity / corruption blacklist for presets and baseline restore.
    static func isProtectedFieldKey(_ key: String) -> Bool {
        IdentityKey.all.contains(key)
            || classify(key) == .identity
            || hardFieldDeniedKeys.contains(key)
            || key == "gD8SNRcHQeIxCAvsp+2vjA"
            || key == "sFTm4FEVKVfdZ0ChdwQY1g"
            || key == "91LyMcx4z1w3SGVeqteMnA"
    }

    /// Complete field-editor write deny set (adds non-cache keys, CacheData
    /// slot literals and `hardFieldDeniedKeys`). Ordinary runtime keys stay
    /// editable when the key already exists and its type is preserved.
    static func isFieldEditorBlockedKey(_ key: String) -> Bool {
        isProtectedFieldKey(key)
            || cacheDataSlotOnlyKeys.contains(key)
            || key == "zHeENZu+wbg7PUprwNwBWg"
            || key == "0L5PkT61qoH1b/B1USWqjQ"
    }

    /// Field-editor removal policy: identity, boot capabilities, region
    /// triplet keys and dangerous/non-cache keys may never be deleted here.
    /// Only ordinary runtime leftovers may be removed (UI still confirms).
    static func canRemoveFieldKey(_ key: String) -> Bool {
        guard !isFieldEditorBlockedKey(key), classify(key) == .runtime else { return false }
        let regionKeys: Set<String> = [
            "h63QSdBCiT/z0WU6rdQv6Q", // country / regionCode
            "zHeENZu+wbg7PUprwNwBWg", // regionInfo
            "yK+xavymRGZ3xWc1tb8XDg", // legacyRegionInfo (RegionInfoFromSysconfig)
            "97JDvERpVwO+GHtthIh7hA", // modelNumber
        ]
        return !regionKeys.contains(key)
    }

    /// Pure field-editor value decision. New keys (`exists == false`) and
    /// protected/blacklisted keys are denied; boot capabilities go through
    /// `decide` with a real Boolean direction; runtime keys use value rules.
    static func decideFieldEdit(
        key: String,
        exists: Bool,
        currentValue: Bool?,
        requested: Bool,
        valueIsBoolean: Bool,
        machine: String,
        osMajor: Int
    ) -> GestaltBootDecision {
        guard exists else { return .deny(.unverifiedCapability) }
        if isProtectedFieldKey(key) || isFieldEditorBlockedKey(key) {
            return .deny(.identityKey)
        }
        switch classify(key) {
        case .identity:
            return .deny(.identityKey)
        case .bootCapability:
            guard valueIsBoolean else { return .deny(.unverifiedCapability) }
            return decide(
                key: key, machine: machine, osMajor: osMajor,
                currentValue: currentValue, requested: requested
            )
        case .runtime:
            return .allow
        }
    }

    // MARK: - Decisions

    /// Decision for a boolean toggle (preset engine / CacheData slot).
    ///
    /// `currentValue` is the value read from CacheExtra or the CacheData slot
    /// before the write; it may already be polluted by an older tool. An ON
    /// value is only kept ON when the capability is verified for this exact
    /// machine and OS — dirty `currentValue == true` is never treated as proof
    /// of native support. Turning OFF is always allowed.
    static func decide(
        key: String,
        machine: String,
        osMajor: Int,
        currentValue: Bool?,
        requested: Bool
    ) -> GestaltBootDecision {
        switch classify(key) {
        case .identity:
            return .deny(.identityKey)
        case .runtime:
            return isProtectedFieldKey(key) && isFieldEditorBlockedKey(key)
                ? .deny(.identityKey) : .allow
        case .bootCapability:
            if hardFieldDeniedKeys.contains(key) {
                return !requested && currentValue == true ? .allow : .deny(.unverifiedCapability)
            }
            if !requested { return .allow }
            return isVerifiedCapability(key, machine: machine, osMajor: osMajor)
                ? .allow : .deny(.unverifiedCapability)
        }
    }

    /// Decision for a non-boolean value write (field editor, region service).
    /// Identity keys are never writable; capability slots are boolean-only,
    /// so changing their shape is refused as well.
    static func decideValueWrite(key: String) -> GestaltBootDecision {
        if hardFieldDeniedKeys.contains(key) || isProtectedFieldKey(key) {
            return .deny(.identityKey)
        }
        switch classify(key) {
        case .identity: return .deny(.identityKey)
        case .bootCapability: return .deny(.unverifiedCapability)
        case .runtime: return .allow
        }
    }

    // MARK: - Verified capability matrix
    //
    // Conservative by design: only machines that ship the capability natively
    // may enable it from a false slot. Unknown machines fail closed. Devices
    // already in the wrong state can always turn the bit OFF (recovery).

    private static let aodMachines: Set<String> = [
        "iPhone15,2", "iPhone15,3",   // iPhone 14 Pro / Pro Max
        "iPhone16,1", "iPhone16,2",   // iPhone 15 Pro / Pro Max
        "iPhone17,1", "iPhone17,2",   // iPhone 16 Pro / Pro Max
        "iPhone18,1", "iPhone18,2",   // iPhone 17 Pro / Pro Max
        "iPhone18,4",                 // iPhone Air
    ]

    private static let aiMachines: Set<String> = [
        "iPhone16,1", "iPhone16,2",   // iPhone 15 Pro / Pro Max
        "iPhone17,1", "iPhone17,2",   // iPhone 16 Pro / Pro Max
        "iPhone17,3", "iPhone17,4",   // iPhone 16 / 16 Plus
        "iPhone17,5",                 // iPhone 16e
        "iPhone18,1", "iPhone18,2",   // iPhone 17 Pro / Pro Max
        "iPhone18,3", "iPhone18,4",   // iPhone 17 / Air
        "iPhone18,5",                 // iPhone 17e
        "iPad16,3", "iPad16,4",       // iPad Pro 11" M4
    ]

    private static let aiKeys: Set<String> = [
        CapabilityKey.appIntelligence,
        CapabilityKey.audioIntelligence,
        CapabilityKey.photosCleanUp,
        CapabilityKey.handwritingSynthesis,
        CapabilityKey.personalTranslator,
        CapabilityKey.siriHub,
        CapabilityKey.onDeviceSiri,
        CapabilityKey.modelPruning,
        CapabilityKey.alwaysListening,
        CapabilityKey.siriOnDevice,
    ]

    private static let aodKeys: Set<String> = [
        CapabilityKey.aod,
        CapabilityKey.aodTime,
        CapabilityKey.aodVibrancy,
        CapabilityKey.aodHighLuminance,
        CapabilityKey.aodFlipbook,
        CapabilityKey.aodFlipbookCount,
    ]

    private static func isVerifiedCapability(
        _ key: String,
        machine: String,
        osMajor: Int
    ) -> Bool {
        let family = machineFamily(machine)
        let isPhone = machine.hasPrefix("iPhone")
        let isPad = machine.hasPrefix("iPad")

        if key == CapabilityKey.dynamicIsland {
            // Every iPhone from the iPhone 14 Pro generation onward.
            return isPhone && (family ?? 0) >= 15
        }
        if aodKeys.contains(key) {
            return aodMachines.contains(machine)
        }
        if key == CapabilityKey.liquidGlassLowPower {
            // Renderer capability: no production machine matrix has been
            // verified yet, so a newly enabled bit stays fail-closed.
            return false
        }
        if aiKeys.contains(key) {
            return aiMachines.contains(machine) && osMajor >= 18
        }
        if key == CapabilityKey.stageManager {
            // M1-era iPad families and later.
            return isPad && (family ?? 0) >= 13
        }
        if key == CapabilityKey.chargeLimit {
            // 80% charge limit shipped with iPhone 15 and later.
            if !isPhone { return false }
            guard let family else { return false }
            if family >= 16 { return true }
            return machine == "iPhone15,4" || machine == "iPhone15,5"
        }
        // Boot chime, iPad-apps class switching, external display and the
        // internal/developer flags remain fail-closed: their boot impact is
        // not verified on any production machine.
        return false
    }

    private static func machineFamily(_ machine: String) -> Int? {
        var digits = ""
        var seenDigit = false
        for character in machine {
            if character.isNumber {
                seenDigit = true
                digits.append(character)
            } else if seenDigit {
                break
            }
        }
        return Int(digits)
    }
}
