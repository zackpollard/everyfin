import AVKit
import UIKit

/// Has the TV show each video in its own colours and at its own rate, as far as whoever owns it lets apps do that, under
/// Match Content in the settings of tvOS. With pages of its own around a video no app gets that from AVPlayer.
final class ScreenMode {
  /// A TV that has said nothing for this long shows whatever it does by now.
  private static let patience: TimeInterval = 5

  private let picture: UIView

  init(_ picture: UIView) { self.picture = picture }

  private var manager: AVDisplayManager? { picture.window?.avDisplayManager }

  var isMatching: Bool { manager?.isDisplayCriteriaMatchingEnabled == true }

  /// Goes on once the TV shows a picture again, which it does not while it changes.
  func suit(_ look: Look, _ goOn: @escaping () -> Void) {
    guard let manager, manager.isDisplayCriteriaMatchingEnabled else { return goOn() }

    manager.preferredDisplayCriteria = Self.describe(look)
    guard manager.isDisplayModeSwitchInProgress else { return goOn() }

    let center = NotificationCenter.default
    var watch: NSObjectProtocol?
    let end = {
      guard let seen = watch else { return }

      watch = nil
      center.removeObserver(seen)
      goOn()
    }
    watch = center.addObserver(forName: .AVDisplayManagerModeSwitchEnd, object: nil, queue: .main) { _ in end() }
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.patience, execute: end)
  }

  /// Back to how the TV shows everything else.
  func rest() { manager?.preferredDisplayCriteria = nil }

  private static func describe(_ look: Look) -> AVDisplayCriteria? {
    // An older one knows the colours of a video only together with its rate.
    guard #available(tvOS 17, *) else { return look.frameRate.flatMap { _ in look.asset.preferredDisplayCriteria } }

    let rate = look.frameRate ?? Double(UIScreen.main.maximumFramesPerSecond)
    return AVDisplayCriteria(refreshRate: Float(rate), formatDescription: look.format)
  }
}
