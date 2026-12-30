import UIKit

@MainActor
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        // The design is a dark-only surface (`color-scheme: dark`).
        window.overrideUserInterfaceStyle = .dark
        window.tintColor = Design.Palette.lime
        window.rootViewController = PracticeViewController()
        window.makeKeyAndVisible()
        self.window = window
    }
}
