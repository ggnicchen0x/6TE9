import Foundation

enum FFGameVariant: String, CaseIterable, Identifiable {
    case ffmax = "com.dts.freefiremax"
    case ffth = "com.dts.freefireth"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .ffmax: return "Free Fire MAX"
        case .ffth: return "Free Fire"
        }
    }

    var shortName: String {
        switch self {
        case .ffmax: return "FF MAX"
        case .ffth: return "FF"
        }
    }

    var resourceFolder: String {
        switch self {
        case .ffmax: return "FFMAX"
        case .ffth: return "FFTH"
        }
    }

    var catalogKey: String {
        switch self {
        case .ffmax: return "ffmax"
        case .ffth: return "ffth"
        }
    }
}

enum FFCheatCategory: String, CaseIterable, Identifiable {
    case aimbotHead
    case aimbotNeck
    case aimbotChest
    case aimbotDrag
    case aimlockFF
    case aimHeadFF
    case aimMagic
    case aimBody
    case aimCoreX
    case aimXLock
    case holoWeapons
    case holoCharacter
    case avatarHead
    case avatarBody
    case avatarFull
    case avatarRooms
    case avatarEmotes
    case compassSlot

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .aimbotHead: return "Aim Head"
        case .aimbotNeck: return "Aim Neck"
        case .aimbotChest: return "Aim Chest"
        case .aimbotDrag: return "Aim Drag"
        case .aimlockFF: return "Aim Lock FF"
        case .aimHeadFF: return "Aim Head FF"
        case .aimMagic: return "Aim Magic"
        case .aimBody: return "Aim Body"
        case .aimCoreX: return "Aim Core X"
        case .aimXLock: return "Aim X Lock"
        case .holoWeapons: return "Holo Weapons"
        case .holoCharacter: return "Holo Character"
        case .avatarHead: return "Avatar Head"
        case .avatarBody: return "Avatar Body"
        case .avatarFull: return "Avatar Full"
        case .avatarRooms: return "Avatar Rooms"
        case .avatarEmotes: return "Avatar Emotes"
        case .compassSlot: return "Compass Slot"
        }
    }

    var icon: String {
        switch self {
        case .aimbotHead: return "scope"
        case .aimbotNeck: return "target"
        case .aimbotChest: return "shield.fill"
        case .aimbotDrag: return "hand.draw.fill"
        case .aimlockFF: return "lock.fill"
        case .aimHeadFF: return "scope"
        case .aimMagic: return "wand.and.stars"
        case .aimBody: return "figure.stand"
        case .aimCoreX: return "bolt.fill"
        case .aimXLock: return "lock.fill"
        case .holoWeapons: return "sparkle"
        case .holoCharacter: return "person.fill"
        case .avatarHead: return "person.crop.circle"
        case .avatarBody: return "figure.stand"
        case .avatarFull: return "person.fill.viewfinder"
        case .avatarRooms: return "house.fill"
        case .avatarEmotes: return "face.smiling.fill"
        case .compassSlot: return "compass.drawing"
        }
    }

    var section: FFCheatSection {
        switch self {
        case .aimbotHead, .aimbotNeck, .aimbotChest, .aimbotDrag,
             .aimlockFF, .aimHeadFF, .aimMagic, .aimBody,
             .aimCoreX, .aimXLock:
            return .aimbot
        case .holoWeapons, .holoCharacter:
            return .visuals
        case .avatarHead, .avatarBody, .avatarFull, .avatarRooms, .avatarEmotes:
            return .avatar
        case .compassSlot:
            return .compass
        }
    }
}

enum FFCheatSection: String, CaseIterable, Identifiable {
    case aimbot
    case visuals
    case avatar
    case compass

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .aimbot: return "Aimbot"
        case .visuals: return "Visuals"
        case .avatar: return "Avatar"
        case .compass: return "Compass"
        }
    }

    var icon: String {
        switch self {
        case .aimbot: return "scope"
        case .visuals: return "eye.fill"
        case .avatar: return "person.crop.circle"
        case .compass: return "compass.drawing"
        }
    }
}

struct FFCheatEntry: Identifiable {
    let id: String
    let category: FFCheatCategory
    let variant: FFGameVariant
    let hasAntenna: Bool
    let featureID: String
    let displayLabel: String
}

private func inferCategory(from featureID: String, name: String) -> FFCheatCategory {
    let lower = featureID.lowercased() + " " + name.lowercased()
    if lower.contains("compassslot") || lower.contains("compass_slot") || lower.contains("compass slot") { return .compassSlot }
    if lower.contains("avatarhead") || lower.contains("avatar_head") || lower.contains("avatar head") { return .avatarHead }
    if lower.contains("avatarbody") || lower.contains("avatar_body") || lower.contains("avatar body") { return .avatarBody }
    if lower.contains("avatarfull") || lower.contains("avatar_full") || lower.contains("avatar full") { return .avatarFull }
    if lower.contains("avatarrooms") || lower.contains("avatar_rooms") || lower.contains("avatar rooms") { return .avatarRooms }
    if lower.contains("avataremotes") || lower.contains("avatar_emotes") || lower.contains("avatar emotes") { return .avatarEmotes }
    if lower.contains("holo") || lower.contains("visual") || lower.contains("character") || lower.contains("skin") {
        if lower.contains("character") || lower.contains("personaje") { return .holoCharacter }
        return .holoWeapons
    }
    if lower.contains("aimcorex") || lower.contains("aim_core_x") || lower.contains("aim core x") { return .aimCoreX }
    if lower.contains("aimxlock") || lower.contains("aim_x_lock") || lower.contains("aim x lock") { return .aimXLock }
    if lower.contains("aimlock") { return .aimlockFF }
    if lower.contains("aimheadff") || lower.contains("aim_head_ff") { return .aimHeadFF }
    if lower.contains("magic") { return .aimMagic }
    if lower.contains("aimbody") || lower.contains("aim_body") { return .aimBody }
    if lower.contains("head") { return .aimbotHead }
    if lower.contains("neck") { return .aimbotNeck }
    if lower.contains("chest") { return .aimbotChest }
    if lower.contains("drag") { return .aimbotDrag }
    return .aimbotDrag
}

enum FFPatchCatalog {

    @MainActor
    static var cloudFeatures: [CloudPatchFeature] = []

    @MainActor
    static var lastFetchError: Error?

    @MainActor
    static func refreshCatalog() async {
        log("catalog: refreshing from server...")
        let start = CFAbsoluteTimeGetCurrent()
        do {
            cloudFeatures = try await CloudPatchService.shared.fetchCatalog(forceRefresh: true)
            lastFetchError = nil
            let elapsed = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)
            log("catalog: refresh complete — \(cloudFeatures.count) features (\(elapsed)ms)")
        } catch {
            let elapsed = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)
            log("catalog: refresh failed — \(error.localizedDescription) (\(elapsed)ms)")
            lastFetchError = error
        }
    }

    @MainActor
    static func loadCatalogIfNeeded() async {
        if cloudFeatures.isEmpty {
            await refreshCatalog()
        } else {
            log("catalog: \(cloudFeatures.count) features already loaded, background refresh...")
            Task { await refreshCatalog() }
        }
    }

    @MainActor
    static func entries(for variant: FFGameVariant) -> [FFCheatEntry] {
        return cloudFeatures.compactMap { feature in
            let hasVariantFile: Bool
            if feature.files != nil {
                hasVariantFile = feature.filename(for: variant) != nil
            } else {
                hasVariantFile = true
            }
            guard hasVariantFile else { return nil }

            let category = inferCategory(from: feature.id, name: feature.name)
            let hasAntenna = feature.name.lowercased().contains("antena")
                || feature.name.lowercased().contains("antenna")

            return FFCheatEntry(
                id: "\(variant.rawValue):\(feature.id)",
                category: category,
                variant: variant,
                hasAntenna: hasAntenna,
                featureID: feature.id,
                displayLabel: feature.name
            )
        }
    }

    @MainActor
    static func allEntries() -> [FFCheatEntry] {
        FFGameVariant.allCases.flatMap { entries(for: $0) }
    }

    static func patchData(for entry: FFCheatEntry, forceRefresh: Bool = false) async throws -> Data {
        var featureKey = entry.featureID
        if let feature = await cloudFeatures.first(where: { $0.id == entry.featureID }),
           feature.files != nil {
            featureKey = "\(entry.featureID)_\(entry.variant.catalogKey)"
        }
        return try await CloudPatchService.shared.fetchPatch(featureID: featureKey, forceRefresh: forceRefresh)
    }
}
