import Flutter
import Foundation

/// What `lib/platform/tvos/kept_store.dart` keeps: the sign-ins and the settings. tvOS throws away every file of an app
/// whenever it needs the room, also while nobody uses it. Only this it leaves alone, and it goes with the app.
final class Kept {
  private static let place = "kept"

  private let channel: FlutterMethodChannel

  init(_ messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "client/kept", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let defaults = UserDefaults.standard
      switch (call.method, call.arguments) {
      case ("recall", _):
        result(defaults.dictionary(forKey: Self.place) ?? [:])
      case ("keep", let all as [String: String]):
        defaults.set(all, forKey: Self.place)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
