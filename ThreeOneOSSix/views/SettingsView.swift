import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var appState: AppState
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.english.rawValue
    @AppStorage("sound.effects.enabled") private var soundEffectsEnabled = true
    @AppStorage("compass.unlock_degree") private var unlockDegree: Int = 0
    @State private var isLoggedIn = ByteAuthService.shared.isLoggedIn
    @State private var updateStatus: String?
    @State private var updateURL: URL?
    @State private var isCheckingUpdate = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        AppLogo()

                        VStack(alignment: .leading, spacing: 3) {
                            Text("Compass").font(.headline)
                            Text("v\(appVersion)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section(language.text("settings.language")) {
                    // Inline, not segmented: with four languages the segmented
                    // control truncates "Tiếng Việt" to "Tiếng…" on a narrow
                    // device. Inline renders one row per language under the
                    // section header, which is also the platform idiom for a
                    // list this long.
                    Picker(language.text("settings.language"), selection: $languageCode) {
                        ForEach(AppLanguage.allCases) { option in
                            Text(option.displayName).tag(option.rawValue)
                        }
                    }
                    .pickerStyle(.inline)
                }

                Section {
                    Toggle(isOn: $soundEffectsEnabled) {
                        Label(
                            language.text("settings.sound_effects"),
                            systemImage: "speaker.wave.2"
                        )
                    }
                    // W5d: store-artwork fallback for icon-less migration
                    // rows; off keeps the app fully offline.
                    Toggle(isOn: Binding(
                        get: { StoreIconFallbackService.isEnabled },
                        set: { StoreIconFallbackService.setEnabled($0) }
                    )) {
                        Label(
                            language.text("settings.storeicon_fallback"),
                            systemImage: "network"
                        )
                    }
                } header: {
                    Text(language.text("settings.sound_effects"))
                } footer: {
                    Text(language.text("settings.sound_effects_footer"))
                }


                Section {
                    HStack {
                        Label("Unlock Degree", systemImage: "location.north.circle")
                        Spacer()
                        Picker("", selection: $unlockDegree) {
                            ForEach(Array(stride(from: 0, through: 350, by: 10)), id: \.self) { deg in
                                Text("\(deg)\u{00B0} \(cardinalName(for: Double(deg)))").tag(deg)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(.white)
                    }
                } header: {
                    Text("Compass Lock")
                } footer: {
                    Text("Point your device to this heading to unlock the app. Default is 0\u{00B0} (North).")
                }

                Section {
                    LabeledContent("Version", value: "v\(appVersion)")
                    Button {
                        checkUpdateManually()
                    } label: {
                        HStack {
                            Label(
                                language.text("settings.check_update"),
                                systemImage: "arrow.triangle.2.circlepath"
                            )
                            Spacer()
                            if isCheckingUpdate {
                                ProgressView().scaleEffect(0.8)
                            }
                        }
                    }
                    .disabled(isCheckingUpdate)
                    if let status = updateStatus {
                        if let url = updateURL {
                            Link(destination: url) {
                                Text(status).font(.footnote).foregroundStyle(AppTheme.accent)
                            }
                        } else {
                            Text(status).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text(language.text("settings.update_header"))
                } footer: {
                    Text(language.text("settings.update_footer"))
                }

                Section {
                    NavigationLink {
                        BackupCenterView()
                    } label: {
                        Label(
                            language.text("backup.title"),
                            systemImage: "externaldrive.badge.timemachine"
                        )
                    }
                }

                Section(language.text("common.device")) {
                    LabeledContent(language.text("dashboard.hardware_model"), value: AppInfo.displayMachineName)
                    LabeledContent(language.text("settings.ios_version"), value: "\(AppInfo.osVersion) (\(AppInfo.osBuild))")
                    LabeledContent(language.text("settings.access_backend"), value: SandboxAccess.backend.displayName)
                    LabeledContent(language.text("settings.app_group"), value: appGroupStatus)
                    NavigationLink {
                        SandboxDiagnosticsView()
                    } label: {
                        Label(language.text("sandbox.diag.title"), systemImage: "stethoscope")
                    }
                }

                if isLoggedIn {
                    Section {
                        Button(role: .destructive) {
                            ByteAuthService.shared.logout()
                            withAnimation(.easeInOut(duration: 0.3)) {
                                isLoggedIn = false
                            }
                            NotificationCenter.default.post(name: .byteDidLogout, object: nil)
                            dismiss()
                        } label: {
                            HStack {
                                Spacer()
                                Label("Logout", systemImage: "rectangle.portrait.and.arrow.right")
                                    .font(.body.weight(.semibold))
                                Spacer()
                            }
                            .foregroundStyle(AppTheme.accent)
                        }
                    }
                }

            }
            .tint(AppTheme.accent)
            .navigationTitle(language.text("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(language.text("common.done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private var appVersion: String { AppInfo.appVersion }

    private func checkUpdateManually() {
        isCheckingUpdate = true
        updateStatus = nil
        updateURL = nil
        Task {
            let outcome = await AppUpdateChecker.checkWithOutcome(force: true)
            await MainActor.run {
                isCheckingUpdate = false
                switch outcome {
                case .updateAvailable(let offer):
                    updateStatus = language.text("settings.update_new", offer.version)
                    updateURL = offer.url
                case .maintenance(let msg):
                    updateStatus = msg
                    updateURL = nil
                case .upToDate:
                    updateStatus = language.text("settings.update_latest")
                    updateURL = nil
                case .failure(let reason):
                    switch reason {
                    case .offline:
                        updateStatus = language.text("update.failure.offline")
                    case .httpStatus(let code):
                        updateStatus = language.text("update.failure.http", Int64(code))
                    case .badResponse:
                        updateStatus = language.text("update.failure.bad_response")
                    case .other(let detail):
                        updateStatus = language.text("update.failure.other") + " " + detail
                    }
                    updateURL = nil
                }
            }
        }
    }

    private func cardinalName(for deg: Double) -> String {
        CompassDirection.cardinalName(for: deg)
    }

    private var appGroupStatus: String {
        guard SandboxAccess.needsWorseQuery else { return "—" }
        return SandboxAccess.appGroup ?? language.text("settings.app_group_missing")
    }

    }