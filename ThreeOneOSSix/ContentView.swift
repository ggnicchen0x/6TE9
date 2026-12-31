import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.appLanguage) private var language
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @EnvironmentObject private var patchDraftCoordinator: PatchDraftCoordinator
    @EnvironmentObject private var patchStore: PatchProjectStore
    @EnvironmentObject private var repositoryStore: PackageRepositoryStore
    @State private var tabNavigation: AppTabNavigationState
    @State private var showSettings = false
    @State private var showLogs = false
    @State private var showAppGroupAlert = false
    @StateObject private var scanCoordinator = ScanCoordinator()
    @EnvironmentObject private var appState: AppState
    @State private var isLoggedIn = ByteAuthService.shared.isLoggedIn
    @State private var showUpdateAlert = false
    @State private var showMaintenanceAlert = false
    @State private var alertUpdateVersion = ""
    @State private var alertDownloadURL: URL?
    @State private var alertMaintenanceMessage = ""

    init() {
#if targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        let initialTab: Int
        if arguments.contains("--simulate-new-tab")
            || arguments.contains("--simulate-sources-tab")
            || arguments.contains("--simulate-installed-tab")
            || arguments.contains("--simulate-patch-tab")
            || arguments.contains("--simulate-features-tab") {
            initialTab = 0
        } else if arguments.contains("--simulate-files-tab") {
            initialTab = 4
        } else if arguments.contains("--simulate-search-tab") {
            initialTab = 5
        } else if arguments.contains("--simulate-cleaner-tab") {
            initialTab = 6
        } else if arguments.contains("--simulate-wallpaper-tab") {
            initialTab = 7
        } else {
            initialTab = 0
        }
        _tabNavigation = State(initialValue: AppTabNavigationState(selectedTab: initialTab))
        _showSettings = State(
            initialValue: arguments.contains("--simulate-settings")
        )
#else
        _tabNavigation = State(initialValue: AppTabNavigationState())
#endif
    }

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                regularLayout
            } else {
                compactLayout
            }
        }
        .tint(AppTheme.accent)
        .imageScale(.small)
        .onChange(of: patchDraftCoordinator.request?.id) { requestID in
            if requestID != nil { tabNavigation.select(AppSection.installed.rawValue) }
        }
        .onChange(of: patchDraftCoordinator.importRequest?.id) { requestID in
            if requestID != nil { tabNavigation.select(AppSection.installed.rawValue) }
        }
        .onAppear {
            tabNavigation.reconcileSelection(with: featureVisibility)
            appState.checkForUpdates()
#if !targetEnvironment(simulator)
            if SandboxAccess.needsWorseQuery, SandboxAccess.appGroup == nil {
                showAppGroupAlert = true
            }
#endif
        }
        .alert(language.text("appgroup.title"), isPresented: $showAppGroupAlert) {
            Button(language.text("common.ok")) {}
        } message: {
            Text(language.text("appgroup.message"))
        }
        .environmentObject(scanCoordinator)
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showLogs) { LogView() }
        .sheet(isPresented: $scanCoordinator.isPresented) {
            ScanProgressSheet()
                .environmentObject(scanCoordinator)
                .environment(\.appLanguage, language)
        }
        .overlay(alignment: .bottom) {
            if scanCoordinator.isRunning && !scanCoordinator.isPresented {
                ScanRunningBanner()
                    .environmentObject(scanCoordinator)
                    .environment(\.appLanguage, language)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .byteDidLogout)) { _ in
            isLoggedIn = false
            tabNavigation.reconcileSelection(with: featureVisibility)
        }
        .onReceive(NotificationCenter.default.publisher(for: .byteUpdateRequired)) { notif in
            if let ver = notif.userInfo?["version"] as? String {
                appState.updateRequiredVersion = ver
                appState.updateDownloadURL = (notif.userInfo?["url"] as? String).flatMap(URL.init(string:))
                appState.maintenanceMessage = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .byteMaintenanceActive)) { notif in
            if let msg = notif.userInfo?["message"] as? String {
                appState.maintenanceMessage = msg
                appState.updateRequiredVersion = nil
            }
        }
        .onChange(of: appState.updateRequiredVersion) { ver in
            if let ver = ver, !ver.isEmpty {
                alertUpdateVersion = ver
                alertDownloadURL = appState.updateDownloadURL
                showUpdateAlert = true
            }
            tabNavigation.reconcileSelection(with: featureVisibility)
        }
        .onChange(of: appState.maintenanceMessage) { msg in
            if let msg = msg, !msg.isEmpty {
                alertMaintenanceMessage = msg
                showMaintenanceAlert = true
            }
            tabNavigation.reconcileSelection(with: featureVisibility)
        }
        .onChange(of: isLoggedIn) { _ in
            tabNavigation.reconcileSelection(with: featureVisibility)
        }
        .alert("Update Required", isPresented: $showUpdateAlert) {
            Button("Update") {
                if let url = alertDownloadURL {
                    UIApplication.shared.open(url)
                }
            }
        } message: {
            Text("New version detected v\(alertUpdateVersion)\n\nPlease update the application to the latest version.")
        }
        .alert("Maintenance", isPresented: $showMaintenanceAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMaintenanceMessage)
        }
        .patchStorePresentation(patchStore)
        .repositoryStorePresentation(repositoryStore, patchStore: patchStore)
    }

    private var compactLayout: some View {
        TabView(selection: tabSelection) {
            ForEach(featureVisibility.visibleSections) { section in
                sectionContent(section)
                    .tabItem {
                        CompactTabLabel(
                            title: language.text(section.titleKey),
                            systemImage: section.systemImage
                        )
                    }
                    .tag(section.rawValue)
            }
        }
    }

    @ViewBuilder
    private var regularLayout: some View {
        if #available(iOS 16.0, *) {
            NavigationSplitView {
                List {
                    ForEach(featureVisibility.visibleSections) { section in
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                tabNavigation.select(section.rawValue)
                            }
                        } label: {
                            Label(language.text(section.titleKey), systemImage: section.systemImage)
                                .fontWeight(section.rawValue == tabNavigation.selectedTab ? .semibold : .regular)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(
                            section.rawValue == tabNavigation.selectedTab
                                ? AppTheme.accent.opacity(0.14)
                                : Color.clear
                        )
                        .accessibilityAddTraits(
                            section.rawValue == tabNavigation.selectedTab ? .isSelected : []
                        )
                    }
                }
                .navigationTitle("Compass")
                .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 300)
            } detail: {
                sectionContent(selectedVisibleSection)
                    .id(selectedVisibleSection.rawValue)
            }
            .navigationSplitViewStyle(.balanced)
        } else {
            compactLayout
        }
    }

    @ViewBuilder
    private func sectionContent(_ section: AppSection) -> some View {
        switch section {
        case .home:
            CompassHomeView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .new:
            RepositoryNewView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .sources:
            RepositorySourcesView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .installed:
            PatchProjectsView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .files:
            AppDataBrowserView(
                tabSession: filesTabSession,
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .search:
            RepositorySearchView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .cleaner:
            CleanerView(onOpenSettings: openSettings)
        case .backup:
            BackupTabView()
        case .wallpapers:
            WallpaperLabView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .cheats:
            FFCheatHubView(onOpenSettings: openSettings)
        case .account:
            FFAccountView(onOpenSettings: openSettings, onLaunchGame: openCheats)
        case .support:
            CompassSupportView()
        }
    }

    private var tabSelection: Binding<Int> {
        Binding(
            get: { tabNavigation.selectedTab },
            set: { tabNavigation.select($0) }
        )
    }

    private var filesTabSession: Binding<FilesTabSession> {
        Binding(
            get: { tabNavigation.filesTabs },
            set: { tabNavigation.setFilesTabs($0) }
        )
    }

    private var featureVisibility: FeatureVisibility {
        FeatureVisibility(
            selectedSections: [.home, .cheats, .cleaner, .account],
            wallpapersSupported: WallpaperFeatureSupportPolicy.isSupported(
                major: AppInfo.versionTuple.major
            ),
            developerModeEnabled: true,
            isLoggedIn: isLoggedIn,
            isMaintenanceActive: appState.maintenanceMessage != nil,
            isUpdateRequired: appState.updateRequiredVersion != nil
        )
    }

    private var selectedVisibleSection: AppSection {
        let selected = AppSection(rawValue: tabNavigation.selectedTab)
        return selected.flatMap {
            featureVisibility.isVisible($0) ? $0 : nil
        } ?? .home
    }

    private func openSettings() {
        showSettings = true
    }

    private func openLogs() {
        showLogs = true
    }

    private func openCheats() {
        isLoggedIn = ByteAuthService.shared.isLoggedIn
        tabNavigation.select(AppSection.cheats.rawValue)
    }
}

private struct CompactTabLabel: View {
    let title: String
    let systemImage: String

    @ViewBuilder
    var body: some View {
        if let image = UIImage(
            systemName: systemImage,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)
        )?.withRenderingMode(.alwaysTemplate) {
            Image(uiImage: image)
        } else {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .medium))
        }
        Text(title)
    }
}

