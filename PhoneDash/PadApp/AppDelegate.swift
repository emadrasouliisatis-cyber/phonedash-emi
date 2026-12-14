import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Dashboard: keep the screen on.
        application.isIdleTimerDisabled = true
        PadServer.shared.start()

        let tabs = UITabBarController()
        let pages: [UIViewController] = [
            MusicViewController(),
            PhotosViewController(),
            ContactsViewController(),
            NavViewController()
        ]
        tabs.viewControllers = pages.map { page in
            let nav = UINavigationController(rootViewController: page)
            nav.navigationBar.barStyle = .black
            nav.navigationBar.tintColor = Theme.accent
            return nav
        }
        tabs.tabBar.barStyle = .black
        tabs.tabBar.tintColor = Theme.accent

        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = tabs
        window.tintColor = Theme.accent
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}
