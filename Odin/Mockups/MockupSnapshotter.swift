#if DEBUG
import SwiftUI
import UIKit

/// Debug-only: renders every mockup at each target screen size and saves PNGs into
/// the app's Documents/Mockups folder. Launch the app with `-snapshotMockups` to run it.
@MainActor
enum MockupSnapshotter {
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-snapshotMockups")
    }

    enum Device: String, CaseIterable {
        case iphone, duoPortrait, duoLandscape

        /// Screen size in points.
        var size: CGSize {
            switch self {
            case .iphone: CGSize(width: 402, height: 874)
            case .duoPortrait: CGSize(width: 669, height: 951)
            case .duoLandscape: CGSize(width: 951, height: 669)
            }
        }

        var horizontalSizeClass: UIUserInterfaceSizeClass {
            self == .iphone ? .compact : .regular
        }
    }

    static func run() async {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        print("ODIN-SNAPSHOT screen \(scene.screen.bounds.size) @\(scene.screen.scale)")
        let folder = URL.documentsDirectory.appending(path: "Mockups")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        for device in Device.allCases {
            for page in MockupPage.allCases {
                let image = await render(page: page, device: device, scene: scene)
                try? image.pngData()?.write(to: folder.appending(path: "\(device.rawValue)-\(page.rawValue).png"))
            }
        }
        print("ODIN-SNAPSHOT done \(folder.path)")
    }

    private static func render(page: MockupPage, device: Device, scene: UIWindowScene) async -> UIImage {
        let root = NavigationStack { page.screen }
            .preferredColorScheme(.light)
            .tint(.odinForest)
        let host = UIHostingController(rootView: root)
        host.traitOverrides.horizontalSizeClass = device.horizontalSizeClass
        host.traitOverrides.verticalSizeClass = .regular

        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: device.size)
        window.rootViewController = host
        window.isHidden = false
        try? await Task.sleep(for: .seconds(1.2))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: device.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        return image
    }
}
#endif
