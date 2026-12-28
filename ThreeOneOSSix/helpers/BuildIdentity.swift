import Foundation

// Build-identity sentinel. The CI "Verify artifact matches source" step
// greps the packaged binary for this exact string to prove the shipped
// IPA was built from the current source tree. Must stay in sync with
// .github/workflows/build-unsigned-ipa.yml's SENTINEL.
//
// Marked @_used and referenced from App.init so Swift -O whole-module
// optimization never dead-code-strips it.
@_used
public let compassBuildIdentitySentinel: StaticString =
    "COMPASS_BUILD_SENTINEL_3_2_14_INTEGRATION"

@inline(never)
public func compassAnchorBuildIdentity() -> String {
    return "\(compassBuildIdentitySentinel)"
}
