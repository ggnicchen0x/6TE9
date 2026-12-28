# Compatibility Migration Report

Project: `3106-main` (the Compass project; the request named `3105-main`, which does not exist in the workspace, so this report treats it as `3106-main`).
Upstream reference: `3106 latest`, v3.2.14 (build 43), dated 2026-12-28, per `update.json` and `CHANGELOG.md`. The upstream folder has no `.git`, so no upstream commit hash is available.
Rollback checkpoint: git tag `pre-compat-migration-2026-12-28` on commit `fdb46d5`, created before any work in this pass.

## Summary

**Update (third pass):** the boot-safety gate from upstream v3.2.14 is ported. `ThreeOneOSSix/helpers/GestaltBootSafetyPolicy.swift` is upstream lines 1 to 392 unchanged, plus a two-line header. Upstream's `FileEditSafetyPolicy` path guard is not imported, because Compass keeps its own path safety. The gate is wired to four Compass write paths: the preset engine (`GestaltPresetEngine.apply`), the MobileGestalt editor (`MobileGestaltService.setFlag`, which checks only bits that are not already ON), the field editor (`GestaltFieldEditorView.saveEntry`, where boot capability keys must take a Boolean value), and the native Siri AI region write (`GestaltRegionService.applySiriAINative`). Two new error cases, `GestaltPresetError.blockedByBootSafety` and `GestaltRegionError.blockedByBootSafety`, carry four-language strings. The new file is registered in `project.pbxproj` (IDs `3106GB01`, `3106GB02`) and in `Tests/run_policy_tests.sh`, and the upstream policy assertions are added to `Tests/main.swift`. **Not compiled and not run:** this machine has no Swift toolchain, so the Swift changes are checked by reading only. The branch is `compat/boot-safety-gate-2026-12-28`, a local commit with no push. The version matrix above is unchanged, because this pass adds no version support. The experimental Siri AI identity spoof is now disabled to match upstream. `GestaltRegionService.applySiriAIExperimental` throws `blockedByBootSafety` before any write, and its body sits under `#if false`. The Region page shows the retirement notice (`gestalt.region.experimental_disabled_notice`, four languages) in place of the enable button. Native Siri AI (`applySiriAINative`) is unchanged, and every model in its table is in the boot-safety AI matrix. One item is still open: identity writes (productType and artwork in `MobileGestaltService.apply`) are not gated.

**Update (fourth pass, upstream v3.2.14 sync):** all 112 files that differ between `3106 latest` and `3106-main/ThreeOneOSSix`, and the 37 files that exist only upstream, were reviewed. Five source files take upstream code that is read-only or additive and changes no version-support decision: `ContainerIdentityResolver.swift` (upstream file, adds the read-only identity xattr), `ContainerBrowserLogic.swift` (appends `ContainerIdentityAttribute`, the parser for the iOS 27.2+ `com.apple.containermanager.identity` xattr; the migration-target block is not taken), `LaunchServicesStore.swift` (upstream file, 27.3 candidate layouts appended after the existing ones, duplicate-record path candidates, directory-existence preference; `allContainerPaths(forBundleID:)` is kept for `ContainerStore`), `ContainerStore.swift` (two hunks only: `readContainerMetadata` uses the identity xattr when the metadata plist is unreadable, and `inferredApp` checks the direct container tags first), and `GestaltPlistMerge.swift` (upstream file: a field import now passes each key through `GestaltBootSafetyPolicy.decideFieldEdit`, so identity keys and unverified capability bits are skipped and counted in `blocked`; `GestaltFieldEditorView` passes the machine and OS major). Tests cover identity-attribute parsing, layout order, the preferred-path helpers, and the identity-key block. **Not compiled and not run** (no Swift toolchain here). The version matrix is unchanged: this pass enables no version. The xattr and LaunchServices changes affect container identification on iOS 27.2 and 27.3 beta 1, the two 27.x lines the existing backends reach, and they are not device-verified.

**Update (second pass):** the changes below are on branch `compat/ios-device-detection-2026-12-28` (commit `2784b17`), pushed to `origin`. They are not merged into `main`.

- Fixed `hw.machine` parsing for Siri AI eligibility: `GestaltRegionService` read the iPhone family by dropping six characters without checking the `iPhone` prefix, so `Mac14,2` parsed as family 14. The parsing now lives in pure `DeviceCPU.iPhoneFamily(machine:)` and `DeviceCPU.isIPad(machine:)`, which return nil for non-iPhone product lines. Regression assertions were added to `Tests/main.swift`.
- CI runner changed from `macos-15-intel` to `macos-15`. Scheme `Compass`, output names and packaging are unchanged.

The rest of this report is from the first pass. Its "no source changes" statement applies only to that pass. Nothing in this report is a build or runtime result. This machine runs Windows and has no Xcode, so no Swift, Objective-C or C code was compiled and no iOS device was tested.

## Protected files

Protected means ImGui-free custom UI, authentication and licensing, backend, branding, and custom Swift views. SHA-256 baseline for 23 files was recorded before any work in this pass and is stored outside the repository. The files are `ByteLoginView`, `ByteAuthService`, `ByteSplashView`, `CompassHome/Lock/SupportView`, `FFAccountView`, `FFCheatHubView`, `CloudPatchService`, `FFPatchCatalog`, `HeadingManager`, `App.swift`, `ContentView.swift`, `DesignSystem.swift`, `Info.plist`, the entitlements file, and the asset catalog. Because no code was modified, all protected files are unchanged. Re-running the hash comparison after this report was written should show the same values.

Note: `ImGui` does not exist in this project. The project is a SwiftUI and Objective-C app, so no ImGui files are tracked.

## Files

Modified: none.
Added: `COMPATIBILITY_MIGRATION.md` (this file).
Removed: none.
Unchanged: every other tracked file.

## Upstream changes and why each one was not migrated

| Upstream change | Where it lives | Dependency | Decision |
|---|---|---|---|
| Kernel build allowlist (`kernelBuildAllowlist`, `isKernelBuildAllowed`) and `kAllowedKernelBuilds` in `offsets.m` | `SupportPolicy.swift`, `offsets.m` | Kernel chain offsets per Apple build | Not migrated. Exploit-dependent. Main has neither table. |
| Positive SoC allowlist (`isKernelSoCFamilyAllowed`) | `SupportPolicy.swift` | Kernel offset branches per SoC | Not migrated. Exploit-dependent. Main's `DeviceCPU.swift` keeps only the A10 check. |
| `KernelChainPolicy`, `ExploitRetryPolicy` (dirty-kernel lockout, full/limited/failed verdict) | `SupportPolicy.swift` | Kernel chain results | Not migrated. Exploit-dependent. |
| worse_query extended to 26.7.3, hotd0g fallback for 27.3.1+ and `24C` builds | `SupportPolicy.swift`, `Hotd0gAccess.swift`, `worse_query.*` | Apple-patched sandbox access bugs | Not migrated. Exploit-dependent. |
| IOSurface UAF probe and runner | `IOSurfaceUAFProbe.swift`, `iosurface_uaf_probe.*`, `IOSurfaceUAFRunner.swift` | Kernel primitive detection | Not migrated. Exploit-dependent. |
| Kernel chain auto-run at startup and unlock flow changes | `App.swift`, `UnlockView.swift`, `KernelExploit.swift` | Kernel chain | Not migrated. Exploit-dependent. Main's `App.swift` and `UnlockView.swift` are protected. |
| Ad-lock feature (`AdLock*`, `AdSniffer*`, `.erosion_adlock` placeholders) | Multiple helpers and views | None on compatibility | Not migrated. Feature work, not compatibility. |
| Update source moved to Gitee (3.2.10, 3.2.11) | `AppUpdateChecker.swift` | Distribution channel | Not migrated. Changing the update endpoint is a product decision, and main's branding and update flow are protected. |
| `FileDocumentPicker` wrapper for `.fileImporter` failures in self-signed environments (3.2.12) | `MigrationView`, `KeypadThemeView`, `MigrationConfigBackupView` | Custom Swift views | Not migrated. Main already has a `UIDocumentPicker` wrapper in `FileBrowserView.swift`. The three call-site views differ from upstream by 19 to 56 diff lines, so they are customized and protected. |
| Region key priority, `RegionInfoFromSysconfig` (3.2.8 upstream and later) | `GestaltRegionService.swift`, `GestaltKeys.swift` | None | Already present in main (`RegionInfoFromSysconfig` appears in 6 main files). No change needed. |
| CacheData hardware bit slots | `MobileGestaltService.swift`, `MGCacheLayout.swift` | None | Already present in main (`CacheData` appears in 7 main files). No change needed. |
| Device CPU A10 family constant `0x67CEEE93` | `DeviceCPU.swift` | None | Already correct in main, identical to upstream. No change needed. |
| CI workflow | `.github/workflows/build-unsigned-ipa.yml` | Runner image and scheme names | Not changed. See below. |
| Log tag `[NXVD/...]` in `Utils.swift` | `Utils.swift` | Branding | Not changed. Main's tag is protected branding. |

## Device and CPU compatibility matrix

Source: values read from code and from the upstream changelog. Nothing here was run on hardware.

| Item | Main (`3106-main`) | Upstream v3.2.14 | Status |
|---|---|---|---|
| Deployment target | iOS 16.0 (4 target entries) | iOS 16.0 | Same |
| A10 Hurricane family constant | `0x67CEEE93` | `0x67CEEE93` | Same, correct |
| A10 on iOS 17 | Refused in Swift and C | Refused in Swift and C | Same |
| Positive SoC allowlist for kernel offsets | None | A12 `0x07d34b9f`, A13 `0x462504d2`, A14/M1 `0x1b588bb3`, A15/M2 `0xda33d83d`, A16 `0x8765edea`, A17 `0x2876f5b5`; A18 and M-series per upstream comment; A10 on iOS 18 only | Not migrated (exploit-dependent). Upstream values are not hardware-verified here. |

## iOS version compatibility matrix

Compatibility means the kernel chain or sandbox-access backend is listed for that version in the source. Verified means the upstream changelog reports hardware testing. The matrix does not assume any version beyond what the source lists.

| iOS range | Backend | Main (`3106-main`) | Upstream v3.2.14 | Verified on hardware (per upstream changelog) |
|---|---|---|---|---|
| 17.0 to 17.7.x | Kernel chain | Listed (A10 refused) | Listed, per-build allowlist | Upstream reports iOS 17.5.1 (iPhone15,4) |
| 18.0 to 18.7.1 | Kernel chain | Listed | Listed, per-build allowlist | Not reported |
| 18.7.2 and later 18.x | Kernel chain | Refused (patched) | Refused (patched) | Not applicable |
| 26.0 to 26.6.1 | bad_query | Listed | Listed | Not reported |
| 26.7 to 26.7.2 | worse_query | Listed | Listed | Not reported |
| 26.7.3 | worse_query | Not listed | Listed | Not reported |
| 27.0 to 27.2.x | worse_query, then hotd0g fallback | worse_query (27.0 to 27.2 unconditional) | worse_query with hotd0g fallback | Not reported |
| 27.3 beta 1 (`24C5037i`) | worse_query | Listed | Listed | Operator-verified (main `verifiedIOS27Builds`) |
| 27.3 beta 2 and later, 27.3.x | worse_query blocked; hotd0g | Blocked (not whitelisted) | hotd0g route, `24C` builds | Not reported |

Main never lists 27.3.1 or any build beyond `24C5037i`. The table does not claim support for any unlisted version.

## Exploit-dependent components: dependencies and authorization

Each item below needs an authorization and verification step before any change. This pass made no change to them.

1. **Kernel chain** (`kexploit/*`, `KernelExploit.swift`, `App.swift` auto-run, `UnlockView.swift`). Depends on Apple kernel bugs (CVE-2025-43510 and CVE-2025-43520, per `SupportPolicy.swift` comments) and on per-build XNU offsets in `offsets.m`. Changing it means changing kernel memory offsets and exploit primitives. Authorization needed: a written scope for the target devices and builds, and confirmation that the work is for devices you own or are authorized to test.
2. **worse_query / bad_query / hotd0g** (`exploit/*`, `Hotd0gAccess.swift`). Depends on sandbox-access bugs that Apple patched in specific builds. Extending it to 27.3.1 or later means new per-build behavior. Authorization needed: the same as item 1.
3. **IOSurface UAF probe** (`IOSurfaceUAFProbe.swift`, `iosurface_uaf_probe.*`). A kernel primitive detection test. It reports whether user-space control of IOSurface registration is possible, and it is not a verified exploit. Authorization needed: same as item 1.

Items 1 to 3 are not migrated. The request asked for each to be documented before any change, and no change was made.

## Hotd0g backend: architecture, interfaces, licensing, integration

The backend is upstream, not Compass. Compass has no hotd0g code and no hotd0g entries in `project.pbxproj`, the bridging header, or `SandboxAccess`. Nothing below is enabled by this pass.

| Part | Upstream location | Role |
|---|---|---|
| C/ObjC shim | `exploit/hotd0g/Hotd0gShim.h` (74 lines), `Hotd0gShim.m` (2263 lines) | Exposes 15 entry points: `hd_connect`, `hd_grant`, `hd_fid_grant`, `hd_photos_grant`, `hd_local_carrier_grant`, `hd_status`, `hd_list`, `hd_read`, `hd_identity`, `hd_signature_info`, `hd_release_extension_handle`, `hd_reset_connection`, `hd_connection_state`, `hd_xpc_interrupted`, `hd_set_logger`. Each grant returns a real `sandbox_extension_consume` handle or a failure. |
| Swift accessor | `helpers/Hotd0gAccess.swift` (585 lines) | Connection state machine, route plan per path category, handle cache with at-most-once release, diagnostics. Lines between `BEGIN_HD_PURE` and `END_HD_PURE` are Foundation-only path policy (`Hotd0gPathPolicy`) that the upstream authors kept testable on macOS. |
| Backend selection | `helpers/SandboxAccess.swift` (`.hotd0g` case, multi-backend fallback) | Not present in Compass. |
| Version routing | `helpers/SupportPolicy.swift` (`supportsHotD0g`, `verifiedIOS27HotD0gBuilds = ["24C69"]`, build-string validators) | Not present in Compass. Routing sends iOS 27.3 beta 2, RC and later to hotd0g. |

Integration requirements, for the authorized development that would follow:

- Two sources in the app target: `Hotd0gShim.m` and `Hotd0gAccess.swift`. Upstream also registers a `hotd0g` group in the project.
- Bridging header: `#import "exploit/hotd0g/Hotd0gShim.h"`.
- Runtime dependencies: an XPC connection to the VoiceShortcuts system service (error 4097 is an interruption of that connection), the FileProvider photos route, and `sandbox_extension_consume`. No extra framework link is needed for hotd0g itself. The `IOKit.framework` link belongs to the IOSurface probe.
- Gating: `verifiedIOS27HotD0gBuilds` and the build-string validators. Compass must not widen them, or add the route, until the backend is authorized and tested on the named builds.

Licensing: the shim header and source carry the GPL-3.0 notice of Simon Münch (lostfnm), 2026, with upstream local modifications noted in upstream `NOTICE.md`. Compass's `NOTICE.md` has no hotd0g entry. Add one before any hotd0g code ships. The project is GPL-3.0, so the license terms match.

Security status: hotd0g is a sandbox escape for named iOS builds. Porting or modifying it is restricted development and needs written authorization. This pass does not port it.

## Upstream sync decisions (fourth pass)

| Upstream change | Decision | Reason |
|---|---|---|
| `ContainerIdentityResolver.swift`: identity xattr reader | Ported (upstream file) | Read-only, no exploit code. |
| `ContainerBrowserLogic.swift`: `ContainerIdentityAttribute` | Ported (identity block only) | Pure parser. |
| `LaunchServicesStore.swift`: 27.3 candidate layouts, duplicate-record paths | Ported, `allContainerPaths` kept | Pure byte parser. The 24C69 layouts are reachable only through a grant backend Compass does not have on 27.3 RC, so they add nothing to current support. |
| `ContainerStore.swift`: `readContainerMetadata` and `inferredApp` tag block | Ported (two hunks) | These are the 27.2 identity fallbacks. |
| `ContainerStore.swift`: resolution rewrite, catalog cache filter, removal of `pickActiveContainer` | Not ported | Behavior change. Upstream drops the Documents-content picker that Compass uses for multi-container apps (the Free Fire case noted in the code). Needs its own review and a multi-container regression test first. Also changes the `grantContainerAccess` signature. |
| `GestaltPlistMerge.swift`: boot gate on field import | Ported, field editor passes machine and OS major | Closes the identity-key overwrite on the field-import path. |
| `GrantRetry.swift`: error codes -12, -13, -4097 | Not ported | Those codes come from the hotd0g local-swap and XPC routes. |
| `SupportPolicy.swift`: 26.7.3 worse_query, hotd0g routing, kernel build and SoC allowlists | Not ported | Version-table change or restricted exploit path. |
| `MGCacheLayout.swift`: key constants via `CapabilityKey` | Not ported | Same values, refactor only. |
| `GestaltKeys.swift`: force-cast in value formatter | Not ported | Compass's optional handling is safer. |
| `DeviceCPU.swift`: no `iPhoneFamily` helper | Compass kept | Compass's version is the earlier fix. |
| `Info.plist`, `DisplayIdentity.m`, `Utils.swift` log tag | Compass kept | Bundle IDs, display name, attribution seed, and log tag are Compass branding. |
| `Features/*`, AdLock, AdSniffer, DeepSlim, KeypadTheme core, BatteryNativeInfo, PersonalizationHub | Not ported | Unrelated features. |

## Compatibility gains and restricted dependencies (fourth pass)

- **Supported-version gains:** none from version tables. The identity xattr and LaunchServices changes may help container identification on iOS 27.2 and 27.3 beta 1. Source-level only, not device-verified.
- **Restricted, blocking iOS 27.3 RC (`24C69`) and later:** the hotd0g backend, as described above.
- **Restricted, blocking iOS 26.7.3:** upstream extends worse_query to 26.7.3 (`patch <= 3`, citing WQFiles #91 on 23H131). Compass stops at 26.7.2. Needs written authorization and a 26.7.3 device test.
- **Restricted, kernel chain:** `kexploit/*`, `offsets.m`/`offsets.h`, the kernel build allowlist, and the SoC allowlist. Needs per-build offsets that are not in this repository.
- **Restricted, IOSurface UAF probe:** `exploit/iosurface_uaf_probe.*`, `IOSurfaceUAFProbe.swift`, `IOSurfaceUAFRunner.swift`, and the IOKit link.
- **Authorization needed before any of the above is modified:** a written scope from the owner, a device test plan for the named builds, and the GPL-3.0 attribution entry.

## Declared test device (not verified)

Profile supplied by the operator. Nothing below was run on the device.

| Field | Value |
|---|---|
| Model | iPhone 14, `iPhone14,7`, Apple A15 Bionic, ARM64e |
| iOS | 26.6.1, reported build `23G83` (not checked against an Apple build list from this machine) |
| Compass path | bad_query. `ExploitSupportPolicy.supportsBadQuery` accepts 26.0 to 26.6.1 by version only, so the build string is not checked. |
| Boot-safety expectations (from `GestaltBootSafetyPolicy` and the tests) | Enabling AOD, Dynamic Island, the 80% charge limit or the AI slot is refused. Turning any of them off is allowed. Boot chime and liquid glass stay fail-closed. |
| Native Siri AI | `iPhone14,7` has no `siriNativeModels` entry, so the native picker has no model for it (`GestaltRegionView.swift:21`). If the AI key is present, `applySiriAINative` also refuses the write through the boot gate (`GestaltRegionService.swift:263`). |
| Next test | Build on GitHub Actions, install the IPA on this device, then check the bad_query grant path and the boot-safety refusals one by one. |

Targets this device does not cover: iOS 27.3 and 27.3.1. Testing on those is pending access to suitable hardware.

Ownership: operator-declared, not independently verified. The operator states this is a personal device and that it is available for authorized backward-compatibility testing. No hardware verification has been done.

## Build validation (fifth pass, by reading only)

No Swift toolchain is available here, so nothing in this section was compiled or run.

- **Policy-test source list:** the three helpers in `Tests/run_policy_tests.sh` that this pass changed (`LaunchServicesStore`, `ContainerBrowserLogic`, `GestaltPlistMerge`) reference no type outside that list. the remaining matches are comments.
- **LaunchServices fixtures:** traced by reading against `Tests/main.swift` (the 27.2/27.3 fixtures).
  - `store272` maps only at bundle offset 0x0c and container offset 0x6c. `27.2` is the first layout with those offsets. the new 27.3 layouts repeat them and win only on strictly more containers or display names, so `27.2` keeps the result. the expected set includes `27.2`.
  - `store273` validates only at bundle offset 0x14, which only `27.3b` reads. the expected result `27.3b` holds.
  - the `maxRecordSize` change (0x25c to 0x260) shortens the scan window by 4 bytes at the tail of the file. neither fixture has a record there.
- **New unit tests:** identity-attribute parsing, layout order, preferred-path helpers and the identity-key field-import block were traced against their implementations.
- **Xattr reader:** the Darwin `getxattr` argument types in `ContainerIdentityResolver.readXattrData` were checked by reading.
- **Call sites:** `readContainerMetadata` runs its xattr read without a grant at the system-directory site. the read returns nil there and the plist fallback still runs.
- **Known limits, not changed:**
  - a field import counts blocked identity keys inside `skipped` and does not name them.
  - an identity key whose imported value equals the current value is still counted as blocked.
  - the `27.3b-confirmed` and `27.3c-confirmed` labels and their "confirmed" comments are upstream claims. nothing here verifies them.
  - `ContainerStore.swift` is compiled by Xcode only. the policy runner does not compile it.
- **CI trigger:** `.github/workflows/build-unsigned-ipa.yml` runs on push and pull request for `3106` and `main`. a push of the compat branch does not start a build. the workflow exists on `main`, so `workflow_dispatch` with `--ref compat/boot-safety-gate-2026-12-28` should work. that command is untested.

## Build and CI

Workflow file: `.github/workflows/build-unsigned-ipa.yml`. It runs on `macos-15` (changed in the second pass) and builds scheme `Compass`. The repository has no shared Xcode scheme (no `xcshareddata`), so CI relies on Xcode creating the `Compass` scheme from the target. Upstream has the same layout.

The runner is `macos-15`, the same image upstream uses. The earlier `macos-15-intel` runner was replaced in the second pass. Scheme `Compass` and the bundle names are protected, so they are kept. Runner availability was not checked from this machine.

Build verification status: **not built here**. The workflow compiles on a macOS runner, which this machine does not have. The release-gate sentinel in the workflow is unchanged.

Exact GitHub Actions instructions:

1. Push `compat/boot-safety-gate-2026-12-28`. This has not been done yet. The branch is local only.
2. Open the Actions tab, select "Build unsigned IPA", click "Run workflow", and choose `compat/boot-safety-gate-2026-12-28`. The push trigger covers only `3106` and `main`, so pushing this branch alone does not start a build.
3. The job runs `bash Tests/run_policy_tests.sh`, then the Release build with `-scheme Compass`, then packages `Compass-<version>-unsigned.ipa`, then checks the sentinel.
4. Download the `Compass-unsigned-ipa` artifact from the run page.

To trigger from a terminal with the GitHub CLI:

```powershell
gh workflow run build-unsigned-ipa.yml --ref compat/boot-safety-gate-2026-12-28
```

## Remaining limitations and blockers

- No compatibility improvement was migrated in this pass. All upstream gains for iOS 26.7 and later are exploit-dependent. Each needs the authorization described above.
- Restricted dependencies that block further progress on the requested targets:
  - **iOS 26.7.3**: upstream extends worse_query to 26.7.3 (`patch <= 3`, citing WQFiles #91 on 23H131). Compass stops at 26.7.2. The change belongs to the restricted worse_query path, and it cannot be verified without a 26.7.3 device.
  - **iOS 27.3 RC (`24C69`) and 27.3.1+**: upstream routes these to the hotd0g backend (`Hotd0gAccess.swift`, `exploit/hotd0g/*`). Compass has no hotd0g code. Porting the route table without the backend would claim support that the app cannot deliver, so it was not done.
  - **Kernel chain** (`kexploit/*`, `offsets.m`, kernel build and SoC allowlists): needs per-build offsets that are not in this repository.
  - Each item above needs written authorization before any restricted file is modified.
- Identity writes: the field-import path is now gated (fourth pass). The productType and artwork writes in `MobileGestaltService.apply` still run without the boot-safety policy.
- The request named `3105-main`. No such folder exists. This report assumes `3106-main`. If `3105-main` is a different project, send its path and this report will be redone against it.
- The Gitee update source (upstream 3.2.10 and 3.2.11) is not migrated. Main's update endpoint and branding are protected, and a channel change is a product decision.
- Swift, Objective-C and C compile status is unknown. Nothing was compiled.
- Runtime compatibility is unknown for every version listed above. No device was tested here.

## Checks to run first

1. Confirm the protected-file hashes match the baseline recorded for this pass.
2. Run the GitHub Actions build (instructions above) and confirm the job passes.
3. Confirm the `macos-15` runner image is available.

## Verify on device

Verification on a device is not possible from this machine. Nothing in this section has been run.
