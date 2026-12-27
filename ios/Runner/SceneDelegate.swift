import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    for ctx in connectionOptions.urlContexts {
      handleIncomingDotaroUrl(ctx.url)
    }
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    for ctx in URLContexts {
      handleIncomingDotaroUrl(ctx.url)
    }
  }

  private func handleIncomingDotaroUrl(_ url: URL) {
    guard url.scheme?.lowercased() == "dotaro", let host = url.host, !host.isEmpty else {
      return
    }
    DotaroSharedStore.setPendingDeepLink(host)
    NotificationCenter.default.post(
      name: Notification.Name("DotaroDeepLinkReceived"),
      object: host
    )
  }
}
