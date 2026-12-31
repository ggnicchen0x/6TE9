import SwiftUI
import PhotosUI
import UIKit

/// Centralized iOS 15 compatibility shims so views preserve their native iOS 16+
/// SwiftUI behavior while compiling and running cleanly on iOS 15.0+.
struct CompatNavigationStack<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationStack {
                content()
            }
        } else {
            NavigationView {
                content()
            }
            .navigationViewStyle(.stack)
        }
    }
}

struct CompatLabeledContent<Content: View>: View {
    private let title: String
    private let content: () -> Content

    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            LabeledContent(title) {
                content()
            }
        } else {
            HStack {
                Text(title)
                Spacer(minLength: 12)
                content()
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.trailing)
            }
        }
    }
}

extension CompatLabeledContent where Content == Text {
    init(_ title: String, value: String) {
        self.title = title
        self.content = { Text(value) }
    }
}

struct CompatShareLink<Label: View>: View {
    private let urlItem: URL?
    private let textItem: String?
    private let label: () -> Label

    init(item: URL, @ViewBuilder label: @escaping () -> Label) {
        self.urlItem = item
        self.textItem = nil
        self.label = label
    }

    init(item: String, @ViewBuilder label: @escaping () -> Label) {
        self.urlItem = nil
        self.textItem = item
        self.label = label
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            if let urlItem {
                ShareLink(item: urlItem) {
                    label()
                }
            } else if let textItem {
                ShareLink(item: textItem) {
                    label()
                }
            }
        } else {
            Button {
                let items: [Any] = [urlItem as Any, textItem as Any].compactMap { $0 }
                CompatSharePresenter.present(items: items)
            } label: {
                label()
            }
        }
    }
}

private enum CompatSharePresenter {
    static func present(items: [Any]) {
        guard !items.isEmpty else { return }
        DispatchQueue.main.async {
            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
                  let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController
                    ?? scene.windows.first?.rootViewController else {
                return
            }
            var presenter = root
            while let presented = presenter.presentedViewController {
                presenter = presented
            }
            let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
            if let popover = vc.popoverPresentationController {
                popover.sourceView = presenter.view
                popover.sourceRect = CGRect(
                    x: presenter.view.bounds.midX,
                    y: presenter.view.bounds.midY,
                    width: 0,
                    height: 0
                )
                popover.permittedArrowDirections = []
            }
            presenter.present(vc, animated: true)
        }
    }
}

/// iOS 14+ PHPickerViewController wrapper for picking a single image without
/// requiring iOS 16's PhotosPicker / PhotosPickerItem.
struct CompatPhotoPickerSheet: UIViewControllerRepresentable {
    let onImageData: (Data?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onImageData: onImageData)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let onImageData: (Data?) -> Void

        init(onImageData: @escaping (Data?) -> Void) {
            self.onImageData = onImageData
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider else {
                onImageData(nil)
                return
            }
            if provider.canLoadObject(ofClass: UIImage.self) {
                provider.loadObject(ofClass: UIImage.self) { object, _ in
                    let data = (object as? UIImage)?.pngData() ?? (object as? UIImage)?.jpegData(compressionQuality: 0.95)
                    DispatchQueue.main.async {
                        self.onImageData(data)
                    }
                }
            } else {
                provider.loadDataRepresentation(forTypeIdentifier: "public.image") { data, _ in
                    DispatchQueue.main.async {
                        self.onImageData(data)
                    }
                }
            }
        }
    }
}

extension View {
    @ViewBuilder
    func compatScrollContentBackgroundHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollContentBackground(.hidden)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatPresentationDetentsMedium() -> some View {
        if #available(iOS 16.0, *) {
            self.presentationDetents([.medium])
        } else {
            self
        }
    }

    @ViewBuilder
    func compatScrollDismissesKeyboardInteractively() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDismissesKeyboard(.interactively)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatNavigationBarDark() -> some View {
        if #available(iOS 16.0, *) {
            self
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarBackground(Color(white: 0.06), for: .navigationBar)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatTracking(_ amount: CGFloat) -> some View {
        if #available(iOS 16.0, *) {
            self.tracking(amount)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatFontWeight(_ weight: Font.Weight) -> some View {
        if #available(iOS 16.0, *) {
            self.fontWeight(weight)
        } else {
            self.font(.body.weight(weight))
        }
    }

    @ViewBuilder
    func compatFormStyleGrouped() -> some View {
        if #available(iOS 16.0, *) {
            self.formStyle(.grouped)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatScrollIndicatorsHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollIndicators(.hidden)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatNavigationDestination<Destination: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        if #available(iOS 16.0, *) {
            self.navigationDestination(isPresented: isPresented, destination: destination)
        } else {
            self.background(
                NavigationLink(destination: destination(), isActive: isPresented) {
                    EmptyView()
                }
                .hidden()
            )
        }
    }

    @ViewBuilder
    func compatFileBrowserDestination(tabSession: Binding<FilesTabSession>) -> some View {
        if #available(iOS 16.0, *) {
            self.navigationDestination(for: FileBrowserDestination.self) { destination in
                FileBrowserView(
                    containerPath: destination.containerPath,
                    startPath: destination.startPath,
                    title: destination.title,
                    bundleID: destination.bundleID,
                    readOnly: destination.readOnly,
                    filesTabSession: tabSession
                )
            }
        } else {
            self
        }
    }

    @ViewBuilder
    func compatFileBrowserDestination(tabSession: Binding<FilesTabSession>?) -> some View {
        if #available(iOS 16.0, *) {
            self.navigationDestination(for: FileBrowserDestination.self) { destination in
                FileBrowserView(
                    containerPath: destination.containerPath,
                    startPath: destination.startPath,
                    title: destination.title,
                    bundleID: destination.bundleID,
                    readOnly: destination.readOnly,
                    filesTabSession: tabSession
                )
            }
        } else {
            self
        }
    }
}

struct CompatFileBrowserLink<Label: View>: View {
    let destination: FileBrowserDestination
    let filesTabSession: Binding<FilesTabSession>?
    @ViewBuilder let label: () -> Label

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationLink(value: destination) {
                label()
            }
        } else {
            NavigationLink {
                FileBrowserView(
                    containerPath: destination.containerPath,
                    startPath: destination.startPath,
                    title: destination.title,
                    bundleID: destination.bundleID,
                    readOnly: destination.readOnly,
                    filesTabSession: filesTabSession
                )
            } label: {
                label()
            }
        }
    }
}

enum CompatSymbol {
    static var terminal: String {
        if #available(iOS 17.0, *) { return "apple.terminal" }
        return "terminal"
    }

    static var terminalFill: String {
        if #available(iOS 17.0, *) { return "apple.terminal.fill" }
        return "terminal.fill"
    }
}
