import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var appState: AppState
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.english.rawValue
    @AppStorage("compass.unlock_degree") private var unlockDegree: Int = 0
    @State private var isLoggedIn = ByteAuthService.shared.isLoggedIn

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    headerCard
                    languageSection
                    compassLockSection
                    deviceSection
                    if isLoggedIn {
                        logoutButton
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 28)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
            .background(
                ZStack {
                    Color.black
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.02),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: UnitPoint(x: 0.5, y: 0.35)
                    )
                    .ignoresSafeArea()
                }
            )
            .tint(AppTheme.accent)
            .navigationTitle(language.text("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(Color(white: 0.06), for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(language.text("common.done")) { dismiss() }
                        .fontWeight(.semibold)
                        .foregroundStyle(AppTheme.accent)
                }
            }
        }
    }

    // MARK: - Header

    private var headerCard: some View {
        HStack(spacing: 12) {
            AppLogo(size: 46)

            VStack(alignment: .leading, spacing: 2) {
                Text("Compass")
                    .font(.callout.weight(.semibold))
                Text(language.text("settings.title"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text("v\(appVersion)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    AppTheme.accent.opacity(0.12),
                    in: Capsule()
                )
        }
        .padding(14)
        .appCardBackground()
    }

    // MARK: - Language

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(language.text("settings.language"))
                .font(.footnote.weight(.bold))
                .foregroundStyle(.secondary)

            VStack(spacing: 0) {
                ForEach(Array(AppLanguage.allCases.enumerated()), id: \.element.id) { index, option in
                    let isSelected = languageCode == option.rawValue
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            languageCode = option.rawValue
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "globe")
                                .font(.footnote)
                                .foregroundStyle(isSelected ? AppTheme.accent : .secondary)
                                .frame(width: 26)
                            Text(option.displayName)
                                .font(.footnote.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(.primary)
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(AppTheme.accent)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < AppLanguage.allCases.count - 1 {
                        Divider().padding(.leading, 44)
                    }
                }
            }
            .appCardBackground()
        }
    }

    // MARK: - Compass Lock

    private var compassLockSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Compass Lock")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Image(systemName: "location.north.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.accent)
                    .frame(width: 26)

                Text("Unlock Degree")
                    .font(.footnote)

                Spacer()

                Menu {
                    ForEach(Array(stride(from: 0, through: 350, by: 10)), id: \.self) { deg in
                        Button {
                            unlockDegree = deg
                        } label: {
                            HStack {
                                Text("\(deg)\u{00B0} \(cardinalName(for: Double(deg)))")
                                if unlockDegree == deg {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text("\(unlockDegree)\u{00B0} \(cardinalName(for: Double(unlockDegree)))")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.primary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.accent)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .appCardBackground()

            Text("Point your device to this heading to unlock the app. Default is 0\u{00B0} (North).")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }

    // MARK: - Device

    private var deviceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(language.text("common.device"))
                .font(.footnote.weight(.bold))
                .foregroundStyle(.secondary)

            VStack(spacing: 0) {
                deviceRow(
                    icon: "iphone",
                    label: language.text("dashboard.hardware_model"),
                    value: AppInfo.displayMachineName
                )
                Divider().padding(.leading, 44)
                deviceRow(
                    icon: "gearshape",
                    label: language.text("settings.ios_version"),
                    value: "\(AppInfo.osVersion) (\(AppInfo.osBuild))"
                )
                Divider().padding(.leading, 44)
                deviceRow(
                    icon: "shield.lefthalf.filled",
                    label: language.text("settings.access_backend"),
                    value: SandboxAccess.backend.displayName
                )
                Divider().padding(.leading, 44)
                deviceRow(
                    icon: "app.badge.checkmark",
                    label: language.text("settings.app_group"),
                    value: appGroupStatus
                )
            }
            .appCardBackground()
        }
    }

    private func deviceRow(icon: String, label: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(width: 26)
            Text(label)
                .font(.footnote)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(value)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
    }

    // MARK: - Logout

    private var logoutButton: some View {
        Button(role: .destructive) {
            ByteAuthService.shared.logout()
            withAnimation(.easeInOut(duration: 0.3)) {
                isLoggedIn = false
            }
            NotificationCenter.default.post(name: .byteDidLogout, object: nil)
            dismiss()
        } label: {
            HStack(spacing: 8) {
                Spacer()
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.footnote.weight(.semibold))
                Text("Logout")
                    .font(.footnote.weight(.semibold))
                Spacer()
            }
            .foregroundStyle(AppTheme.accent)
            .padding(.vertical, 14)
            .appCardBackground()
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    private var appVersion: String { AppInfo.appVersion }

    private func cardinalName(for deg: Double) -> String {
        CompassDirection.cardinalName(for: deg)
    }

    private var appGroupStatus: String {
        guard SandboxAccess.needsWorseQuery else { return "—" }
        return SandboxAccess.appGroup ?? language.text("settings.app_group_missing")
    }
}
