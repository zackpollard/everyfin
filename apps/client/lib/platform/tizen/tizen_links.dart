import '../platform.dart';
import '../shared/host_links.dart';
import '../shared/said_map.dart';

/// What `Links.cs` hears. Samsung's own start page wraps what it opens in an app as `{"values": …}`, so the others do as well.
class TizenLinks implements AppLinks {
  final _host = HostLinks();

  @override
  Future<void> begin(void Function(String address) onOpen) => _host.begin((said) {
    if (readMap(said)['values'] case final String address) {
      onOpen(address);
    }
  });
}
