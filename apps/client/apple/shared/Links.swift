import Foundation

#if os(macOS)
  import FlutterMacOS
#else
  import Flutter
#endif

/// The addresses that others open with the app, for `lib/platform/shared/host_links.dart`. The system hands them over before
/// there is a window.
final class Links {
  static let shared = Links()

  private var channel: FlutterMethodChannel?
  /// From before Dart has asked.
  private var first: String?
  private var isHeard = false

  func listen(to messenger: FlutterBinaryMessenger) {
    isHeard = false
    channel = FlutterMethodChannel(name: "client/links", binaryMessenger: messenger)
    channel?.setMethodCallHandler { [unowned self] _, result in
      isHeard = true
      result(first)
      first = nil
    }
  }

  func hear(_ url: URL) {
    if isHeard {
      channel?.invokeMethod("open", arguments: url.absoluteString)
    } else {
      first = url.absoluteString
    }
  }
}
