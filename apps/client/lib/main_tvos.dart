import 'client.dart';
import 'i18n.dart';
import 'platform/tvos/tvos_platform.dart';

void main() => runClient(TvosPlatform.load, on: DeviceKind.tv, licences: TvosPlatform.licences);
