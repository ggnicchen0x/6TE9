import Foundation

/// Single source of truth for the Compass API origin. HTTPS only.
/// Tests/run_transport_policy_tests.sh fails the build if a cleartext origin
/// or an ATS exception for this host is reintroduced.
enum CompassEndpoint {
    static let baseURLString = "https://fi7.bot-hosting.cloud:25037"
}
