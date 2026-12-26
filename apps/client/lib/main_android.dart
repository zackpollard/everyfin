import 'client.dart';
import 'i18n.dart';
import 'platform/android/android_platform.dart';
import 'start_row_keeper.dart';

/// `Program.kt` says in [args] what this runs on.
void main(List<String> args) {
  final kind = DeviceKind.values.byName(args.single);
  runClient(_loaderFor(kind), on: kind, licences: AndroidPlatform.licences);
}

/// Where Android starts the app without a page, see `StartPage.kt`.
@pragma('vm:entry-point')
void renewStartPage(List<String> args) {
  final kind = DeviceKind.values.byName(args.single);
  runUnseen(_loaderFor(kind), on: kind, work: keepStartPage);
}

PlatformLoader _loaderFor(DeviceKind kind) =>
    (logger, {required http}) => AndroidPlatform.load(logger, http: http, kind: kind);
