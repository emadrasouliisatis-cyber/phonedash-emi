import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = PhoneViewController()
        window.makeKeyAndVisible()
        self.window = window

        PhoneServer.shared.start()
        if KeepAlive.shared.enabled {
            KeepAlive.shared.start()
        }
        return true
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Runs a call / map request that arrived while the app was in the background.
        ActionRunner.shared.appBecameActive()
    }
}
