// language: Swift, file: SceneDelegate.swift
// *UIKit lifecycle on purpose: the scene delegate is where iOS delivers inbound URLs
//  and the source bundle id; SwiftUI's .onOpenURL hides the caller identity*
import UIKit
import SwiftUI

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene,
               willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let winScene = scene as? UIWindowScene else { return }

        let host = UIHostingController(rootView: RootView())
        host.view.backgroundColor = UIColor.systemGroupedBackground

        let win = UIWindow(windowScene: winScene)
        win.rootViewController = host
        window = win
        win.makeKeyAndVisible()

        for ctx in connectionOptions.urlContexts {
            CaptureStore.shared.record(
                url: ctx.url,
                via: "scene.connect",
                sourceApp: ctx.options.sourceApplication,
                annotation: ctx.options.annotation.map { "\($0)" },
                options: ctx.options.openInPlace ? ["openInPlace": "true"] : [:]
            )
        }
        for act in connectionOptions.userActivities {
            CaptureStore.shared.record(userActivity: act, via: "scene.connect.activity")
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for ctx in URLContexts {
            CaptureStore.shared.record(
                url: ctx.url,
                via: "scene.openURLContexts",
                sourceApp: ctx.options.sourceApplication,
                annotation: ctx.options.annotation.map { "\($0)" },
                options: ctx.options.openInPlace ? ["openInPlace": "true"] : [:]
            )
        }
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        CaptureStore.shared.record(userActivity: userActivity, via: "scene.continue")
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        NotificationCenter.default.post(name: .capturesDidChange, object: nil)
    }
}
