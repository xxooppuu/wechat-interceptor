// language: Swift, file: AppDelegate.swift
// *UIApplicationMain root; every entry vector is wired so nothing lands nowhere*
import UIKit

@UIApplicationMain
final class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        CaptureStore.shared.bootstrap()

        // cold launch, pre-scene fallback: the URL that started us
        if let url = launchOptions?[.url] as? URL {
            let src = launchOptions?[.sourceApplication] as? String
            let anno = launchOptions?[.annotation] as? String
            CaptureStore.shared.record(url: url, via: "launchOptions",
                                       sourceApp: src, annotation: anno)
        }
        if let acts = launchOptions?[.userActivityDictionary] as? [AnyHashable: Any] {
            for (_, v) in acts {
                if let act = v as? NSUserActivity {
                    CaptureStore.shared.record(userActivity: act, via: "launchOptions.activity")
                }
            }
        }
        return true
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        UISceneConfiguration(name: "Default Configuration",
                             sessionRole: connectingSceneSession.role)
    }

    // legacy / non-scene entry point — harmless when the scene path wins
    func application(_ app: UIApplication,
                     open url: URL,
                     options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        let src = options[.sourceApplication] as? String
        let anno = options[.annotation].map { "\($0)" }
        var extra: [String: String] = [:]
        if let oi = options[.openInPlace] { extra["openInPlace"] = "\(oi)" }
        CaptureStore.shared.record(url: url, via: "appDelegate",
                                   sourceApp: src, annotation: anno, options: extra)
        return true
    }

    func application(_ application: UIApplication,
                     continue userActivity: NSUserActivity,
                     restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        CaptureStore.shared.record(userActivity: userActivity, via: "appDelegate.continue")
        return true
    }
}
