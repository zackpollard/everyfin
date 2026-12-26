import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../components/dialog.dart';
import '../i18n.dart';
import '../scope.dart';
import 'guest_sheet.dart';
import 'open_title.dart';

/// Goes on with what another app has opened in this one: the code of a device that is to be signed in, or a title. That waits
/// for whoever still has to say who is watching.
class LinkHost extends StatefulWidget {
  const LinkHost({super.key, required this.navigator, required this.child});

  final GlobalKey<NavigatorState> navigator;
  final Widget child;

  @override
  State<LinkHost> createState() => _LinkHostState();
}

class _LinkHostState extends State<LinkHost> {
  late final Services _services = ServicesScope.of(context);
  late final List<void Function()> _stops;

  @override
  void initState() {
    super.initState();
    final Services(:guestRequest, :titleWish, :accounts) = _services;
    _stops = [
      for (final one in [guestRequest, titleWish, accounts.question]) one.listen((_) => _ask()),
    ];
    _ask();
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    super.dispose();
  }

  /// Somebody else brings other pages, which are only there after this.
  void _ask() => WidgetsBinding.instance
    ..addPostFrameCallback((_) => mounted ? _open() : null)
    ..scheduleFrame();

  void _open() {
    final Services(:guestRequest, :titleWish, :accounts) = _services;
    if (accounts.question.value != null) {
      return;
    }

    final pages = widget.navigator.currentContext!;
    if (guestRequest.value case final DeviceRequest request) {
      guestRequest.value = null;
      _letIn(pages, request);
    }
    if (titleWish.value case final TitleWish wish) {
      openWishedTitle(pages, wish);
    }
  }

  void _letIn(BuildContext pages, DeviceRequest request) {
    final serverId = request.findServer(_services.accounts);
    unawaited(
      serverId == null
          ? tell(pages, title: t('guests_nobody'), detail: describeStrangeServer(request))
          : letGuestsIn(pages, request, serverId: serverId),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
