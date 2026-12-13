import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    do {
      try excludeDatabaseDirectoryFromBackup()
    } catch {
      NSLog("SaveMate could not apply the database backup exclusion.")
      return false
    }
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func excludeDatabaseDirectoryFromBackup() throws {
    let applicationSupport = FileManager.default.urls(
      for: .applicationSupportDirectory,
      in: .userDomainMask
    )[0]
    let databaseDirectory = applicationSupport.appendingPathComponent(
      "SaveMate",
      isDirectory: true
    )
    try FileManager.default.createDirectory(
      at: databaseDirectory,
      withIntermediateDirectories: true
    )
    var resourceValues = URLResourceValues()
    resourceValues.isExcludedFromBackup = true
    var excludedDirectory = databaseDirectory
    try excludedDirectory.setResourceValues(resourceValues)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DeviceTimezoneEvents")
    DeviceTimezoneEventsPlugin.register(with: registrar)
  }
}

private final class DeviceTimezoneEventsPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterEventChannel(
      name: "savemate/device_timezone_changes",
      binaryMessenger: registrar.messenger()
    )
    let instance = DeviceTimezoneEventsPlugin()
    channel.setStreamHandler(instance)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    eventSink = events
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(timezoneDidChange),
      name: NSNotification.Name.NSSystemTimeZoneDidChange,
      object: nil
    )
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    NotificationCenter.default.removeObserver(self)
    eventSink = nil
    return nil
  }

  @objc private func timezoneDidChange() {
    eventSink?(Date().timeIntervalSince1970 * 1000)
  }
}
