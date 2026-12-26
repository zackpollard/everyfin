import Flutter
import UIKit

/// Fills the screen with the app. That is see-through, so that the picture of a video can lie below it.
final class AppController: UIViewController {
  private let engine = FlutterEngine(name: "app")
  private let flutter: FlutterViewController
  private let picture = PictureView()
  private lazy var screen = ScreenMode(picture)
  /// They only listen to the app.
  private var helpers: [AnyObject] = []

  init(isComingBack: Bool) {
    engine.run(withEntrypoint: nil)
    let messenger = engine.binaryMessenger
    flutter = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
    let controls = MediaControls(messenger)
    let videos = Videos(messenger, picture: picture)
    videos.onPress = { controls.press($0) }
    super.init(nibName: nil, bundle: nil)
    videos.suitScreen = { [unowned self] in screen.suit($0, $1) }
    videos.restScreen = { [unowned self] in screen.rest() }
    let screened = Abilities(messenger, hasScreenRates: { [unowned self] in screen.isMatching })
    helpers = [
      Device(messenger, isComingBack: isComingBack), Kept(messenger), screened, Sound(messenger), controls, videos,
      Keyboard(messenger) { [weak self] in self?.view },
    ]
    Links.shared.listen(to: messenger)
    #if DEVELOPMENT
      helpers.append(Development(messenger))
    #endif
  }

  required init?(coder: NSCoder) { nil }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = UIColor(named: "Background")
    flutter.isViewOpaque = false
    flutter.view.backgroundColor = .clear
    addChild(flutter)
    for layer in [picture, flutter.view!] {
      layer.frame = view.bounds
      layer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      view.addSubview(layer)
    }
    flutter.didMove(toParent: self)
  }

  /// What the remote does goes to the app, which has a highlight of its own.
  override var preferredFocusEnvironments: [UIFocusEnvironment] { [flutter] }
}
