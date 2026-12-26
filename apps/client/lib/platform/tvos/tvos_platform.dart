import 'dart:io';
import 'dart:ui';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../constants.dart';
import '../platform.dart';
import '../shared/apple_capabilities.dart';
import '../shared/apple_clock.dart';
import '../shared/apple_player.dart';
import '../shared/claiming_player.dart';
import '../shared/device_sound.dart';
import '../shared/disk_pictures.dart';
import '../shared/host_controls.dart';
import '../shared/host_links.dart';
import '../shared/neighbour_search.dart';
import '../shared/picture_memory.dart';
import '../shared/playlist_relay.dart';
import '../shared/video_hole.dart';
import 'kept_store.dart';
import 'tvos_device.dart';
import 'tvos_keyboard.dart';

/// An Apple TV has the player of an iPhone, and is used like every other TV.
class TvosPlatform implements ClientPlatform {
  TvosPlatform._({
    required this.store,
    required TvosDevice device,
    required TvosFacts facts,
    required AppleAbilities abilities,
    required ApplePlayer videos,
    required HttpClient http,
  }) : _device = device,
       _facts = facts,
       _abilities = abilities,
       _videos = videos,
       _http = http;

  /// The program around the app is made of this. By the name of the file.
  static const licences = {'flutter-tvos': 'flutter_tvos'};

  /// [http] fetches the pictures.
  static Future<TvosPlatform> load(Logger logger, {required HttpClient http}) async {
    final device = TvosDevice(logger);
    final (facts, abilities, store) = await (
      device.describe(),
      AppleAbilities.ask(logger),
      KeptStore.open(logger),
    ).wait;
    if (facts.isSimulated) {
      _ignoreSecondHighlight();
    }
    return TvosPlatform._(
      store: store,
      device: device,
      facts: facts,
      abilities: abilities,
      videos: ApplePlayer(logger),
      http: http,
    );
  }

  /// Flutter always has its tree for screen readers in the simulator. tvOS moves a highlight of its own through that with
  /// every arrow, and scrolls the page to it. On a device it does so only while VoiceOver or Switch Control runs.
  static void _ignoreSecondHighlight() => PlatformDispatcher.instance.onSemanticsActionEvent = null;

  final TvosDevice _device;
  final TvosFacts _facts;
  final AppleAbilities _abilities;
  final ApplePlayer _videos;
  final HttpClient _http;

  @override
  String get deviceName => _facts.kind;

  @override
  String get software => _facts.system;

  @override
  final KeyValueStore store;

  @override
  final DeviceClock clock = AppleClock();

  @override
  late final VideoPlayer player = ClaimingPlayer(_videos, DeviceSound(), waitsForRest: true);

  @override
  final PlaylistRelay relay = LoopbackRelay();

  @override
  DeviceUse get use => DeviceUse.shared;

  /// tvOS stops every app that is out of sight, unless there is something to hear.
  @override
  WhileHidden get whileHidden => WhileHidden.music;

  @override
  Observable<bool>? get hasWindow => null;

  @override
  SleepWatch? get sleep => null;

  @override
  bool get isNear => false;

  @override
  bool get isPointedAt => false;

  @override
  bool get hasTextInput => false;

  @override
  SystemKeyboard get keyboard => const TvosKeyboard();

  @override
  bool get hasKeysOfComposing => false;

  @override
  bool get hasVolume => false;

  @override
  bool get needsScreensaver => true;

  @override
  final Observable<AtHand> atHand = Observable(const (touch: false, pointer: false, keyboard: false));

  @override
  final Observable<Rect?> windowButtons = Observable(null);

  @override
  FullScreen? get fullScreen => null;

  @override
  ScreenCare? get screenCare => null;

  @override
  SmallWindow? get smallWindow => null;

  @override
  AppMenus? get menus => null;

  @override
  IconChoice? get iconChoice => null;

  /// Every Apple TV has 2 GB or more. tvOS ends apps that take too much, and has these given up before it does.
  @override
  int get pictureMemory => choosePictureMemory(_facts.memory, least: 64 << 20, most: 256 << 20);

  @override
  PlaybackCapabilities get capabilities => _abilities.capabilities;

  @override
  PictureStore openPictures(
    DateTime Function() now, {
    required KnownAddresses? Function(String serverId) addressesOf,
  }) => DiskPictures(Directory('${_facts.cache}/pictures'), http: _http, now: now, addressesOf: addressesOf);

  /// Only Apple's word for each app lets it ask everyone at home at once. A development build asks nobody but the Mac around
  /// the simulated device it runs on.
  @override
  ServerDiscovery get discovery => NeighbourSearch(
    findOwn: devBridgeUrl.isEmpty ? NeighbourSearch.findOwnAddresses : () async => [InternetAddress.loopbackIPv4],
    isRefused: _device.isKeptFrom,
    openSettings: _device.openSettings,
  );

  @override
  CastSearch? get castSearch => null;

  @override
  CodeReader? get codeReader => null;

  @override
  PictureChooser? get pictureChooser => null;

  @override
  final AppLinks links = HostLinks();

  /// tvOS has its titles above the first row of apps only from a second program within the app.
  @override
  StartPage? get startPage => null;

  @override
  Network? get network => null;

  /// There is no browser on an Apple TV.
  @override
  OtherApps? get otherApps => null;

  @override
  final MediaControls mediaControls = HostControls();

  @override
  SystemPlayer? get systemPlayer => null;

  @override
  MediaTreeHost? get mediaTree => null;

  /// tvOS throws away whatever an app has loaded as soon as it needs the room.
  @override
  TitleKeeping? get titles => null;

  @override
  Car? get car => null;

  @override
  Observable<bool>? get hasSoundOutput => null;

  @override
  Widget buildVideo(BuildContext context) =>
      VideoHole(picture: _videos.pictureSize, shape: _videos.shape, onFrame: _videos.moveTo);

  @override
  Future<void> keepScreenOn({required bool isOn}) => _device.keepScreenOn(isOn: isOn);

  @override
  bool get screensaverHidesApp => true;

  @override
  bool get isComingBack => _facts.isComingBack;

  /// Apple wants Back to lead out of every app without a question.
  @override
  BackAtStart get backAtStart => BackAtStart.hides;

  @override
  Future<void> exit() => _device.leave();

  /// Only a computer or a shop puts apps on it.
  @override
  Future<VersionWay?> findVersionWay() async => const VersionTold();
}
