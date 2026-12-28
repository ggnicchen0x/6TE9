# Compatibility Migration Report

Project: `3106-main` (the Compass project; the request named `3105-main`, which does not exist in the workspace, so this report treats it as `3106-main`).
Upstream reference: `3106 latest`, v3.2.14 (build 43), dated 2026-12-28, per `update.json` and `CHANGELOG.md`. The upstream folder has no `.git`, so no upstream commit hash is available.
Rollback checkpoint: git tag `pre-compat-migration-2026-12-28` on commit `fdb46d5`, created before any work in this pass.

## Summary

**Update (third pass):** the boot-safety gate from upstream v3.2.14 is ported. `ThreeOneOSSix/helpers/GestaltBootSafetyPolicy.swift` is upstream lines 1 to 392 unchanged, plus a two-line header. Upstream's `FileEditSafetyPolicy` path guard is not imported, because Compass keeps its own path safety. The gate is wired to four Compass write paths: the preset engine (`GestaltPresetEngine.apply`), the MobileGestalt editor (`MobileGestaltService.setFlag`, which checks only bits that are not already ON), the field editor (`GestaltFieldEditorView.saveEntry`, where boot capability keys must take a Boolean value), and the native Siri AI region write (`GestaltRegionService.applySiriAINative`). Two new error cases, `GestaltPresetError.blockedByBootSafety` and `GestaltRegionError.blockedByBootSafety`, carry four-language strings. The new file is registered in `project.pbxproj` (IDs `3106GB01`, `3106GB02`) and in `Tests/run_policy_tests.sh`, and the upstream policy assertions are added to `Tests/main.swift`. **Not compiled and not run:** this machine has no Swift toolchain, so the Swift changes are checked by reading only. The branch is `compat/boot-safety-gate-2026-12-28`, a local commit with no push. The version matrix above is unchanged, because this pass adds no version support. The experimental Siri AI identity spoof is now disabled to match upstream. `GestaltRegionService.applySiriAIExperimental` throws `blockedByBootSafety` before any write, and its body sits under `#if false`. The Region page shows the retirement notice (`gestalt.region.experimental_disabled_notice`, four languages) in place of the enable button. Native Siri AI (`applySiriAINative`) is unchanged, and every model in its table is in the boot-safety AI matrix. One item is still open: identity writes (productType and artwork in `MobileGestaltService.apply`) are not gated.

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
- Identity writes are not gated: productType and artwork writes in `MobileGestaltService.apply` still run without the boot-safety policy.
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
