# 3106 Upgrade Report — v3.2.8 → v3.2.14 (Build 43)

## Target versions

- Starting baseline: **v3.2.8** (customized as "Compass", branded fork)
- Target upstream: **v3.2.14 (build 43)**, 2026-12-xx
- Branch used: `upgrade/v3.2.14-integration` (from `main`)
- Intermediate releases covered: v3.2.9, v3.2.10, v3.2.11, v3.2.12, v3.2.13, v3.2.14

## Upstream release summary (what the upgrade brings)

### v3.2.12 (build 40)
- **AdLock subsystem**: 26 apps, 65 known splash-ad cache paths; AppGroup scan; whitelist (per-app / AppGroup / exact path); custom paths constrained to container or AppGroup subtree. Lock = truncate + write `0444 .erosion_adlock` marker + chmod dir `0555`. Restore sets dir back to `0755`, removes marker.
- **CleanerCatalog** honors `.erosion_adlock` markers (skipped in scan/measure/delete). Measure cache bumped to v2.
- **Battery Gestalt policy**: modern iPhone 15+/16/newer iPad lock `legacyBattery` preset off.
- **FileDocumentPicker** fix: three `.fileImporter` call sites switched to UIKit `UIDocumentPickerViewController` (`asCopy: true`).
- **WiFiSharePolicy**: Basic auth allows empty / case-insensitive username; constant-time PIN comparison.

### v3.2.13 (build 42)
- **hotd0g sandbox backend**: new, for iOS 27.3 `24C` family builds. Real sandbox-extension handle LRU with eviction cleanup. VoiceShortcuts XPC `4097` fast-fail + short cooldown.
- **worse_query**: `26.7.3`, `23G90` (`26.6.2`) added. Non-container `Library` / `Media` cross-backend fallback. Caches swap lock + power-loss flush hardening.
- **PersonalizationHubView**: wallet card faces, status bar overrides, Liquid Glass / Metal HUD toggles, native camera prefs, AirDrop permanent everyone, Watch cross-version pairing, CarPlay wallpapers, passcode keypad themes, custom icons, home layout snapshots, badge shortcuts, call-recording mute, whitelist import/export.
- **Diagnostic suite**: AdSniffer, DeepSlim, Ringtone maker (.m4r writer), APFS CoW vault (AVXVault), cross-media routing (RMXHub), Voice Memos export (RMXVoice), Apple Intelligence 3-channel diag (DGZAI), Powerlog telemetry (DGZPower), `.ips` / kernel-panic / Jetsam parser (DGZCrash).
- **Boot-safety / anti-brick**: MobileGestalt unified non-pre-truncating in-place write (`F_FULLFSYNC` + readback + rollback), `CacheUUID` / length / version checks across field edit, import, file replace, backup restore. "Restore true hardware identity" rescue. Retail devices permanently blocked from enabling `IsSupervised`. Kernel chain restricted to exact public build + SoC whitelist; failure locks retry until real reboot (via `kern.boottime`).
- **Symlink / path-traversal / SQLite WAL / active-mapping** hardening in file manager, cleaner, config-package import, ZIP extract, dual-app migration.

### v3.2.14 (build 43)
- **hotd0g iOS 27.3 fixes** (GitHub #3):
  - Visible carrier file `Documents/3106.carrier` (was hidden `.CarrierMarker_DoNotDelete` — LocalStorage FileProvider does not index dotfiles).
  - Relative-path base changed from carrier file to Documents (parent).
  - `/private/var/mobile/Library` uses `fid=<inode>` root grant (stat → inode → traversal fallback).
  - PhotosFileProvider restricted to `Media` and `Containers` (not `Library`).
  - Interrupted XPC reset before cached grant → fixes `xpc-interrupted: fast-fail before local-swap`.
  - 27.3.1 `24C101` goes through hotd0g runtime probe gating.
  - Four new i18n diagnostic messages for 4097 (mach-lookup refused, missing application-identifier, Bundle ID mismatch, service not answering).
- **Cleaner normalization**: container root normalization distinguishes grant/open failure from "actually empty". Scan count + reason surfaced.

## Project directories

- Primary (customized): `./3106-main/` — the `main` branch, untouched from the user's prior commits before this work; migration branch `upgrade/v3.2.14-integration` is where all changes land.
- Reference (read-only, never modified): `./3106 new released/`.

## Approach

Three-way-style selective merge with v3.2.14 as the integration target. Because no clean v3.2.8 baseline was available for an automated 3-way, each divergent file was triaged manually:

1. **Grep-based ownership scan**: `Compass | ByteAuth | ByteSplash | ByteLogin | FFCheatHub | FFAccount | FFPatchCatalog | CloudPatchService | HeadingManager | FFIcon | FFMaxIcon` over all `*.swift` found **25 brand-touched files**. Those were held back from blind overwrite.
2. **New-only upstream files** (82): copied verbatim.
3. **Pure-upstream modified files** (92): overwritten from v3.2.14.
4. **Brand-touched / config files** (33): manually merged or preserved.

## Files added (82)

### helpers/ (16)
`AdLockCatalog.swift`, `AdLockPolicy.swift`, `AdLockSentinel.swift`, `AdLockService.swift`, `AdLockStore.swift`, `AdSnifferCore.swift`, `AdSnifferService.swift`, `BatteryNativeInfoPolicy.swift`, `DeepSlimCore.swift`, `DeepSlimService.swift`, `GestaltBootSafetyPolicy.swift`, `Hotd0gAccess.swift`, `IOSurfaceUAFProbe.swift`, `IOSurfaceUAFRunner.swift`, `KeypadThemeCore.swift`, `RegionCodeOnlyCore.swift`

### views/ (5)
`AdCacheBlockerView.swift`, `AdLockSupportViews.swift`, `AdSmartSnifferView.swift`, `DeepSlimmingView.swift`, `PersonalizationHubView.swift`

### Features/ (71 — new tree)
`CardFX/` (10 files inc. CallTone, CarPlay wallpaper, Wallet card),
`CrossMediaFX/` (6 files — RMXHub, RMXVoice),
`DiagFX/` (10 files — AI / Crash / Power telemetry, SpringRefresh),
`HomeLayoutFX/` (3 files — HLX core, store, organizer view),
`KeypadLockFX/` (3 files — passcode keypad),
`PrefsFX/` (13 files — camera switches, Liquid Glass, radio, settings transfer, system tweaks),
`RingtoneFX/` (3 files — .m4r writer),
`Shared/` (3 files — layout, UI components, hub search),
`StatusBadgeIconFX/` (13 files — badges, icon themes, status archive),
`VaultFX/` (3 files — AVXVault APFS CoW vault)

### exploit/ (3)
`exploit/hotd0g/Hotd0gShim.h`, `exploit/hotd0g/Hotd0gShim.m`, `exploit/iosurface_uaf_probe.c`, `exploit/iosurface_uaf_probe.h`

### Tests/ (3)
`FeatureSyncExtraTests.swift`, `MigrationSafetyExtraTests.swift`, `PolicyExtraTests.swift`

### docs / meta
`docs/releases/3.2.12.md`, `docs/releases/3.2.13.md`, `docs/releases/3.2.14.md`, `update.json`

## Files modified (upstream overwritten verbatim) — 92

Pure-upstream helpers (no custom markers): `ActivityHistory`, `AppSaveBackupService`, `AppTabNavigationState`, `AppUpdateChecker`, `BackupCenter`, `CleanerCatalog`, `CleanerHistory`, `CleanerMeasureCache`, `CleanerSafetyPolicy`, `ContainerBrowserLogic`, `ContainerIdentityResolver`, `ContainerSizeMeter`, `ContainerStore`, `CrashLogCleaner`, `DevicePatchService`, `DisplayIdentity.m`, `FileManagerService`, `FileReplaceService`, `FileReplacementService`, `FullBackupService`, `GestaltKeys`, `GestaltPlistMerge`, `GestaltPresets`, `GestaltRegionService`, `GrantRetry`, `KernelExploit`, `KeypadThemeService`, `LaunchServicesStore`, `LimitedCleanerService`, `MGCacheLayout`, `MigrationAppResolver`, `MigrationCheckpointStore`, `MigrationConfigBackupService`, `MigrationEngine`, `MigrationFileCopy`, `MigrationModels`, `MigrationRenameAuditor`, `MigrationResumeService`, `MigrationTaskCenter`, `MigrationTreeScanner`, `MobileGestaltService`, `PatchPackageCodec`, `PatchTransaction`, `SQLiteSidecarPolicy`, `SandboxAccess`, `SandboxDiagnostics`, `SecureZIPArchive`, `SupervisedModeService`, `SupportPolicy`, `Utils`, `WiFiShareConnection`, `ZIPArchiveExtractor`

Pure-upstream views: `BackendNoticeBanner`, `CleanerView`, `FileBrowserView`, `FileInfoView`, `FileReplaceView`, `FilesTabSwitcherView`, `GestaltCardsView`, `GestaltFieldEditorView`, `GestaltRegionView`, `HexViewerView`, `KeypadThemeView`, `MigrationConfigBackupView`, `MigrationProgressView`, `MigrationResumeView`, `MigrationView`, `MobileGestaltEditorView`, `PlistEditorView`, `SandboxDiagnosticsView`, `SupervisedModeView`, `UnlockBanner`, `UnlockView`, `WallpaperLabView`, `WiFiShareView`

Pure-upstream kexploit: `kexploit_opa334.h/m`, `krw.h/m`, `kutils.m`, `offsets.h/m`, `sandbox_escape.h/m`, `vnode.m`

Pure-upstream exploit: `worse_query.h`, `worse_query.m`

Tests shell scripts: `Tests/main.swift`, `run_migration_tests.sh`, `run_policy_tests.sh`, `run_sandbox_static_tests.sh`, `verify_migration_main.swift.txt`

## Files manually merged (branded)

| File | Action | Notes |
|---|---|---|
| `ThreeOneOSSix/App.swift` | surgical merge | Added `MobileGestaltService.registerSafetyIntegrations()` + `BackupCenter.shared.recoverPendingJournals()` in init; Compass lock, ByteSplash gating, ByteAuth heartbeat, `compass://` URL activation, `.3106cfg` import route all preserved. |
| `ThreeOneOSSix/Info.plist` | version bump only | CFBundleShortVersionString 1.1.2 → 3.2.14; CFBundleVersion 34 → 43. All Compass strings, `com.compass.app` bundle id, `compass` URL scheme, NSAppTransportSecurity exception for `fi7.bot-hosting.cloud` (ByteAuth backend), NSLocationWhenInUseUsageDescription, NSPhotoLibraryAddUsageDescription kept. |
| `ThreeOneOSSix/ThreeOneOSSix.entitlements` | preserved | `group.com.compass.app` App Group kept (not the upstream `group.com.qingtang.3106`). |
| `ThreeOneOSSix/ThreeOneOSSix-Bridging-Header.h` | additive | Added `exploit/iosurface_uaf_probe.h` and `exploit/hotd0g/Hotd0gShim.h`. |
| `ThreeOneOSSix.xcodeproj/project.pbxproj` | upstream base + custom re-registered | See "Xcode project" below. |
| `ThreeOneOSSix/helpers/WiFiSharePolicy.swift` | merged | Upstream security merge (constant-time Basic auth with empty/case-insensitive user, symlink-resolving containment, HTTP security headers). Compass username and realm kept. |
| `ThreeOneOSSix/{en,ko,vi,zh-Hans}.lproj/Localizable.strings` | script merge | Upstream v3.2.14 keys as base (2828/lang) + Compass/ByteAuth custom keys overlaid (main wins on conflict); final 2907 keys/lang. |

## Files held as main (custom-only or branded; no functional upstream improvement worth forced merge)

- `ThreeOneOSSix/ContentView.swift` — custom 5-tab layout with ByteAuth gating and FFCheatHub/FFAccount tabs.
- `ThreeOneOSSix/views/FeatureHubView.swift` — user intentionally stripped from 450 LOC to 90 LOC.
- `ThreeOneOSSix/views/SettingsView.swift` — custom Compass lock + ByteAuth sections.
- `ThreeOneOSSix/views/OnboardingView.swift` — 586-line diff is mostly brand-string substitution.
- `ThreeOneOSSix/views/DesignSystem.swift` — fully custom dark theme (red accent, card modifiers, CompassDirection enum).
- `ThreeOneOSSix/views/{Acknowledgements,AppDataBrowser,LogView,Repository{Home,Marketplace,Sources}}View.swift` — brand-only diffs ("Compass" ↔ "3106"), no functional upstream improvements.
- `ThreeOneOSSix/helpers/DisplayIdentityAttribution.swift`, `PackageRepositoryStore.swift` — brand-only.
- `README.md`, `README.en.md`, `AGENTS.md`, `CHANGELOG.md`, `NOTICE.md` — preserved per upgrade spec.
- `.github/workflows/build-unsigned-ipa.yml`, `.gitignore` — preserved per upgrade spec.
- `dist/SHA256SUMS.txt` — not meaningful without a build; left as main.
- `docs/RISKS.md` — minor doc; left as main.

## Files removed

None. All custom files intact.

## Xcode project

`project.pbxproj` replaced with upstream v3.2.14 (1645 lines) then:

- `PRODUCT_BUNDLE_IDENTIFIER = com.qingtang.3106` → `com.compass.app` (both Debug and Release configs).
- `MARKETING_VERSION = 3.2.14` and `CURRENT_PROJECT_VERSION = 43` (already correct from upstream).
- 11 custom Swift files re-registered via `scripts` python patch (reused main's stable IDs: `3106FF*`, `BYTE0A*`, `COMP0B*`):

| File | Build ID | FileRef ID | Group |
|---|---|---|---|
| `FFPatchCatalog.swift`   | `3106FF11` | `3106FF01` | helpers |
| `CloudPatchService.swift`| `3106FF15` | `3106FF05` | helpers |
| `HeadingManager.swift`   | `COMP0B11` | `COMP0B01` | helpers |
| `ByteAuthService.swift`  | `BYTE0A11` | `BYTE0A01` | helpers |
| `FFCheatHubView.swift`   | `3106FF12` | `3106FF02` | views |
| `FFAccountView.swift`    | `3106FF13` | `3106FF03` | views |
| `ByteLoginView.swift`    | `BYTE0A13` | `BYTE0A03` | views |
| `ByteSplashView.swift`   | `BYTE0A15` | `BYTE0A05` | views |
| `CompassHomeView.swift`  | `BYTE0A17` | `BYTE0A07` | views |
| `CompassSupportView.swift`| `BYTE0A19`| `BYTE0A09` | views |
| `CompassLockView.swift`  | `COMP0B13` | `COMP0B03` | views |

Each gets 4 entries: PBXBuildFile, PBXFileReference, views/helpers group membership, PBXSourcesBuildPhase.

`FFIcon.imageset` and `FFMaxIcon.imageset` require no per-entry registration — the `Assets.xcassets` folder reference (`3105A031`) picks them up automatically.

Patcher script kept at `scripts/patch_pbxproj.py` of the scratchpad (not checked in).

## Upstream improvements integrated

| Area | Where | Form |
|---|---|---|
| iOS 27.3 / 27.3.1 / 27.3.x hotd0g sandbox | new helpers `Hotd0gAccess`, `IOSurfaceUAFProbe`, `IOSurfaceUAFRunner`; exploit `hotd0g/Hotd0gShim`, `iosurface_uaf_probe.c/h`; bridging header imports | file add |
| iOS 26.7.3, 23G90 (26.6.2) worse_query support | overwritten `exploit/worse_query.{h,m}` | overwrite |
| Boot-safety MobileGestalt in-place write + rollback | overwritten `MobileGestaltService`, `GestaltPlistMerge`, `MGCacheLayout`; new `GestaltBootSafetyPolicy` | overwrite + add + App.swift init |
| Cache cleaner `.erosion_adlock` protection, v2 measure cache | overwritten `CleanerCatalog`, `CleanerMeasureCache`, `CleanerSafetyPolicy`, `CrashLogCleaner`, `LimitedCleanerService`, `CleanerView` | overwrite |
| Battery Gestalt protection | new `BatteryNativeInfoPolicy`; overwritten `GestaltPresets` | overwrite + add |
| Symlink / path-traversal / SQLite WAL hardening | overwritten `FileManagerService`, `MigrationEngine`, `MigrationFileCopy`, `MigrationTreeScanner`, `SQLiteSidecarPolicy`, `SecureZIPArchive`, `ZIPArchiveExtractor`, `PatchPackageCodec`, `PatchTransaction` | overwrite |
| Dual-app migration safety | overwritten `MigrationAppResolver`, `MigrationCheckpointStore`, `MigrationConfigBackupService`, `MigrationEngine`, `MigrationModels`, `MigrationRenameAuditor`, `MigrationResumeService`, `MigrationTaskCenter`, `MigrationView` | overwrite |
| Kernel-chain `kern.boottime` retry lock | overwritten `KernelExploit`, `kexploit/*`, `exploit/worse_query.*` | overwrite |
| Wi-Fi share auth security + path containment + HTTP security headers | merged `WiFiSharePolicy`; overwritten `WiFiShareConnection`, `WiFiShareView` | merge + overwrite |
| App update checker outcome-bearing probe | overwritten `AppUpdateChecker`; App.swift already wired via `appState.checkForUpdates()` | overwrite |
| AdLock full subsystem | new `AdLock{Catalog,Policy,Sentinel,Service,Store}`, `AdCacheBlockerView`, `AdLockSupportViews` | file add |
| AdSniffer | new `AdSniffer{Core,Service}`, `AdSmartSnifferView` | file add |
| DeepSlim safety-whitelisted slimming | new `DeepSlim{Core,Service}`, `DeepSlimmingView` | file add |
| PersonalizationHub + Features/ tree | new `PersonalizationHubView` + 71 Features/ files | file add |
| New localization keys | script-merged into all 4 `Localizable.strings` | merge |
| Journal recovery on launch | App.swift init adds `BackupCenter.shared.recoverPendingJournals()` background call | surgical merge |
| MG safety integrations registered before replay | App.swift init adds `MobileGestaltService.registerSafetyIntegrations()` | surgical merge |

## Customizations preserved (verification)

- Bundle identifier `com.compass.app` — pbxproj + Info.plist + entitlements App Group `group.com.compass.app`.
- Display name **Compass** — Info.plist `CFBundleDisplayName` + `CFBundleName`.
- URL schemes: `compass`, `threeoneossix` — Info.plist + App.swift `onOpenURL` branch.
- Permission strings (Compass needs X) — Info.plist.
- `NSAppTransportSecurity` exception for `fi7.bot-hosting.cloud` (ByteAuth backend) — Info.plist.
- `NSLocationWhenInUseUsageDescription` (Compass heading) — Info.plist.
- Custom Swift files intact: `ByteAuthService`, `CloudPatchService`, `FFPatchCatalog`, `HeadingManager`, `ByteLoginView`, `ByteSplashView`, `CompassHomeView`, `CompassLockView`, `CompassSupportView`, `FFAccountView`, `FFCheatHubView`.
- Assets intact: `FFIcon.imageset`, `FFMaxIcon.imageset`, `AppIcon-1024.png` (main's icon kept over upstream's).
- Custom i18n keys retained: 79 Compass / ByteAuth / FF-specific keys per language (profile UI, license activation, lock screen, FF cheat hub).
- Dark theme `DesignSystem.swift` with red accent + Compass dial (left as main).
- Simplified `FeatureHubView` (left as main).
- Custom `ContentView` 5-tab layout with ByteAuth gating (left as main).
- GitHub Actions workflow (`.github/workflows/build-unsigned-ipa.yml`) — preserved.
- `.gitignore`, `CHANGELOG.md`, `README.md`, `README.en.md`, `AGENTS.md`, `NOTICE.md` — preserved.

## Merge conflicts resolved

- `ThreeOneOSSix-Bridging-Header.h`: additive — both new upstream imports appended.
- `ThreeOneOSSix.entitlements`: single-line diff on App Group — kept main (`group.com.compass.app`).
- `Info.plist`: version bump only — all brand strings preserved.
- `WiFiSharePolicy.swift`: took upstream body for the security merge, then replaced `username = "3106"` → `username = "Compass"` and `realm = "3106 Wi-Fi Transfer"` → `realm = "Compass Wi-Fi Transfer"` with sed.
- `project.pbxproj`: took upstream whole (so that all 82 new files land registered), then patched `PRODUCT_BUNDLE_IDENTIFIER` back and re-added the 11 custom Swift file entries via `patch_pbxproj.py` (4 pbxproj sections each).
- `Localizable.strings` × 4: parsed both as ordered dicts, merged with main-wins conflict policy, main-only keys appended at end.
- `App.swift`: inserted two upstream lines in `init()` after `TempSpaceRegistry.purgeExpired()`.

## Compatibility matrix

| iOS | Status |
|---|---|
| ≤ 26.6.0 | worse_query path (unchanged from main — upstream improvements to Caches swap lock + flush applied) |
| 26.6.2 (`23G90`) | **new** worse_query support (upstream) |
| 26.7.0 – 26.7.2 | worse_query (unchanged) |
| 26.7.3 | **new** worse_query support (upstream) |
| 27.0 – 27.2 | worse_query (unchanged) |
| 27.3 beta 1 (`24C5037i`) | worse_query primary, hotd0g fallback |
| 27.3 (`24C69`), 27.3.1 (`24C101`), 27.3.x (`24C`-family) | **new** hotd0g primary via runtime grant + open/write probe; worse_query as safety net |

iOS 25 and below unchanged. A10/A10X device gating unchanged. Kernel-chain whitelist now locks retry via `kern.boottime` until real reboot (anti-panic hardening).

## Test results

Static-only; no macOS / iOS device available on this Windows host.

- `grep` verification: all 11 custom Swift files registered 4× each in `project.pbxproj` (44 total matches — confirmed).
- `grep` verification: both new upstream APIs called from App.swift exist in overwritten helpers (`MobileGestaltService.registerSafetyIntegrations`, `BackupCenter.shared.recoverPendingJournals`).
- i18n merge: 4 × 2907 keys, lossless preserve of all 1657 main keys.
- Shell test scripts not run (bash on Windows; targets Swift build artifacts not present here).

## Build status

**Not built here.** Windows host, no `xcodebuild`. Build must be verified on macOS or via the GitHub Actions `build-unsigned-ipa.yml` workflow.

```
# To build on macOS:
cd 3106-main
xcodebuild -project ThreeOneOSSix.xcodeproj \
           -scheme ThreeOneOSSix \
           -configuration Release \
           -destination 'generic/platform=iOS' \
           CODE_SIGNING_ALLOWED=NO \
           build

# To run the policy tests:
bash Tests/run_policy_tests.sh
bash Tests/run_migration_tests.sh
bash Tests/run_sandbox_static_tests.sh
```

Expected static breakage to watch for on first build:
- None known from the API-presence check. All upstream helpers referenced by main's held-back views (`MigrationTaskCenter`, `BackupCenter`, `AppUpdateChecker`) retain their public shapes.
- If a held-back view references a removed upstream symbol, the compiler error will localize it; apply the matching upstream rename or re-overwrite that one view.

## Remaining issues (not integrated this pass)

These would require deep per-section SwiftUI merging to layer upstream additions into the user's stripped / branded versions, which this automated pass left untouched to avoid losing the user's intentional simplifications:

1. **`views/FeatureHubView.swift`** — main is 90 LOC, upstream is 450. Upstream adds a global search bar across all tools and NavigationLink rows for AdCacheBlocker, AdSmartSniffer, DeepSlimming, PersonalizationHub, Vault. Decision: left stripped per the user's prior intent. New tools are reachable only once the user re-wires them; files compile and are registered.
2. **`views/SettingsView.swift`** — upstream adds a `BackupCenterView` NavigationLink, an experimental-mode `@AppStorage` gate (`FeatureVisibility.developerModeStorageKey`), and a manual update check UI driven by `AppUpdateChecker.checkWithOutcome()`. Main keeps the Compass lock-degree and ByteAuth sections. The three new upstream Settings rows should be hand-pasted into a free section of `SettingsView`.
3. **`views/ContentView.swift`** — main is 320 LOC with 5 tabs, ByteAuth gating, FFCheatHub + FFAccount tabs. Upstream simplifies to 277 LOC. Kept as main. If the user later wants new tools in the default feature tab, the entry points live in `PersonalizationHubView`.
4. **`views/OnboardingView.swift`** — 586-line diff; a pass through the diff would isolate functional upstream copy-string improvements from the brand swaps. Kept as main (brand-first).
5. **`CHANGELOG.md`** — main's log not advanced to 3.2.14. User's call whether to append the upstream 3.2.9–3.2.14 entries to the Compass changelog.
6. **`dist/SHA256SUMS.txt`** — stale. Regenerated by the build.

## Changes requiring physical-device verification

- hotd0g sandbox backend on iOS 27.3 / 27.3.1 / 27.3.x `24C` family: mach-lookup grant, `fid=<inode>` root for Library, visible `Documents/3106.carrier` write, Containers/Media PhotosFileProvider routing, XPC `4097` reset-and-retry.
- Kernel chain `kern.boottime` retry lock on a device where the chain actually panics once.
- MobileGestalt in-place write + `F_FULLFSYNC` + readback + rollback on a device where the write is forcibly interrupted.
- AdLock scan / lock / restore on real app containers (Taobao, JD, Meituan, 腾讯视频 etc.) + whitelist auto-restore.
- DeepSlim safety whitelist vs. real cache sizes.
- Battery native-info display on iPhone 15 / 16 / modern iPad; `legacyBattery` preset auto-off suggestion.
- File picker (`UIDocumentPickerViewController`) three call sites — tap response.
- Wi-Fi share Basic auth with empty username and case-insensitive `Compass` user from Safari / Chrome / Firefox password managers.
- Four-language UI on each new PersonalizationHub / AdLock / DeepSlim / AdSmartSniffer screen.

## Branches and rollback

- Active work: `upgrade/v3.2.14-integration`
- Fallback: `main` (unchanged; 3 commits ago == pre-upgrade state).
- To abandon: `git switch main && git branch -D upgrade/v3.2.14-integration`.
- No force-push or publish performed.

## Commits made

1. `Phase A+B: integrate v3.2.14 — new upstream files + pure-upstream helpers/views overwritten` — 195 files, +X, -Y.
2. `Phase C: pbxproj integration, App.swift merge, i18n merge, header & plist bumps` — 9 files, +5702, -179.
