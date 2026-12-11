import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var receiptReader: ReceiptNativeReader?
  private var authChannel: FlutterMethodChannel?
  private var pendingAuthLink: String?
  @discardableResult
  func receiveAuthLink(_ url: URL) -> Bool {
    guard url.scheme == "mise", url.host == "auth-callback", url.path.isEmpty || url.path == "/" else { return false }
    pendingAuthLink = url.absoluteString
    authChannel?.invokeMethod("authLink", arguments: url.absoluteString)
    return true
  }
  override func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
    if receiveAuthLink(url) { return true }
    return super.application(app, open: url, options: options)
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let url = launchOptions?[.url] as? URL { receiveAuthLink(url) }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    receiptReader = ReceiptNativeReader(messenger: engineBridge.applicationRegistrar.messenger())
    authChannel = FlutterMethodChannel(name: "mise/auth_links", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    authChannel?.setMethodCallHandler { [weak self] call, result in
      guard call.method == "getInitialLink" else { result(FlutterMethodNotImplemented); return }
      let value = self?.pendingAuthLink
      self?.pendingAuthLink = nil
      result(value)
    }
  }
}
