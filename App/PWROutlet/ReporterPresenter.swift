import SwiftUI
import UIKit

/// Presents the problem reporter above whatever sheet is already on screen.
@MainActor
enum ReporterPresenter {
    private static weak var presentedHost: ReporterHostingController?
    private static var isPresenting = false

    static var isShowing: Bool {
        if isPresenting { return true }
        if let host = presentedHost, host.presentingViewController != nil || host.view.window != nil {
            return true
        }
        guard let root = keyWindow()?.rootViewController else { return false }
        return containsReporter(root)
    }

    static func present(model: FieldTestModel) {
        if isShowing { return }
        guard let window = keyWindow(), let root = window.rootViewController else { return }
        let presenter = topmostViewController(from: root)
        if presenter is ReporterHostingController { return }
        if presenter.presentedViewController is ReporterHostingController { return }

        model.pendingScreenshot = captureScreen(window: window, presenter: presenter)
        let host = ReporterHostingController(model: model)
        host.modalPresentationStyle = .pageSheet
        presentedHost = host
        isPresenting = true
        presenter.present(host, animated: true) {
            isPresenting = false
            (window as? ShakeDetectingWindow)?.bringSimulateShakeControlToFront()
        }
    }

    static func dismiss() {
        isPresenting = false
        guard let host = presentedHost ?? findReporterHost() else { return }
        presentedHost = nil
        if host.presentingViewController != nil {
            host.dismiss(animated: true)
        }
    }

    static func captureScreen(window: UIWindow, presenter: UIViewController) -> Data? {
        let view = presenter.view ?? window
        let bounds = view.bounds.isEmpty ? window.bounds : view.bounds
        let renderer = UIGraphicsImageRenderer(bounds: bounds)
        let image = renderer.image { _ in
            view.drawHierarchy(in: bounds, afterScreenUpdates: false)
        }
        return image.pngData()
    }

    static func topmostViewController(from root: UIViewController) -> UIViewController {
        if let presented = root.presentedViewController, !presented.isBeingDismissed {
            return topmostViewController(from: presented)
        }
        if let navigation = root as? UINavigationController, let visible = navigation.visibleViewController {
            return topmostViewController(from: visible)
        }
        if let tabs = root as? UITabBarController, let selected = tabs.selectedViewController {
            return topmostViewController(from: selected)
        }
        for child in root.children {
            if child.presentedViewController != nil, child.presentedViewController?.isBeingDismissed != true {
                return topmostViewController(from: child)
            }
        }
        return root
    }

    private static func containsReporter(_ root: UIViewController) -> Bool {
        if root is ReporterHostingController { return true }
        if let presented = root.presentedViewController, containsReporter(presented) {
            return true
        }
        return root.children.contains(where: containsReporter)
    }

    private static func findReporterHost() -> ReporterHostingController? {
        guard let root = keyWindow()?.rootViewController else { return nil }
        return findReporterHost(in: root)
    }

    private static func findReporterHost(in root: UIViewController) -> ReporterHostingController? {
        if let host = root as? ReporterHostingController { return host }
        if let presented = root.presentedViewController, let host = findReporterHost(in: presented) {
            return host
        }
        for child in root.children {
            if let host = findReporterHost(in: child) { return host }
        }
        return nil
    }

    private static func keyWindow() -> UIWindow? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }
}

final class ReporterHostingController: UIHostingController<ReporterSheet>, UIAdaptivePresentationControllerDelegate {
    private let model: FieldTestModel

    init(model: FieldTestModel) {
        self.model = model
        super.init(rootView: ReporterSheet(model: model))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        presentationController?.delegate = self
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        model.showReporter = false
    }
}
