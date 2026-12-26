import Flutter
import UIKit

/// What `lib/platform/shared/computer.dart` and `lib/platform/tvos/tvos_device.dart` ask of the device.
final class Device {
  private let channel: FlutterMethodChannel

  init(_ messenger: FlutterBinaryMessenger, isComingBack: Bool) {
    channel = FlutterMethodChannel(name: "client/device", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch (call.method, call.arguments) {
      case ("describe", _):
        result(Self.describe(isComingBack: isComingBack))
      case ("keepScreenOn", let isOn as Bool):
        UIApplication.shared.isIdleTimerDisabled = isOn
        result(nil)
      case ("openSettings", _):
        UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) { _ in result(nil) }
      case ("leave", _):
        // What Home on the remote does. Flutter knows how only where nothing is around its own page.
        UIApplication.shared.perform(#selector(URLSessionTask.suspend))
        result(nil)
      case ("isKeptFrom", let neighbour as String):
        HomeAccess.isDenied(to: neighbour) { result($0) }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func describe(isComingBack: Bool) -> [String: Any] {
    let device = UIDevice.current
    return [
      "kind": device.model, "system": "\(device.systemName) \(device.systemVersion)",
      "memory": Int64(ProcessInfo.processInfo.physicalMemory),
      "cache": FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].path, "isComingBack": isComingBack,
      "isSimulated": isSimulated,
    ]
  }

  #if targetEnvironment(simulator)
    private static let isSimulated = true
  #else
    private static let isSimulated = false
  #endif
}
