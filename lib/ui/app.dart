import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../i18n/texts.dart';
import 'home_page.dart';
import 'login_page.dart';
import 'manager_page.dart';
import 'school_page.dart';
import 'look.dart';
import 'services.dart';

class SmartMaitrinApp extends StatefulWidget {
  const SmartMaitrinApp(this.services, {super.key, this.network = const Stream.empty()});
  final Services services;

  /// An event each time the network has returned.
  final Stream<void> network;

  @override
  State<SmartMaitrinApp> createState() => _SmartMaitrinAppState();
}

class _SmartMaitrinAppState extends State<SmartMaitrinApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  late final StreamSubscription<void> _network;
  late bool _inside = widget.services.api.person != null;

  Services get s => widget.services;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _network = widget.network.listen((_) => _run());
    s.sync.addListener(_watch);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _network.cancel();
    s.sync.removeListener(_watch);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _run();
  }

  void _run() {
    if (s.api.person != null) unawaited(s.sync.run());
  }

  /// Signed in or out: pages that were open belong to the other state.
  void _watch() {
    final inside = s.api.person != null && !s.sync.signInNeeded;
    if (inside == _inside) return;
    _navigator.currentState?.popUntil((r) => r.isFirst);
    s.go(firstTab);
    setState(() => _inside = inside);
  }

  @override
  Widget build(BuildContext context) => ServicesScope(
      services: s,
      child: ListenableBuilder(
          listenable: s.t,
          builder: (context, _) => MaterialApp(
              navigatorKey: _navigator,
              title: s.t('appName'),
              debugShowCheckedModeBanner: false,
              theme: Look.theme(),
              locale: Locale(s.t.lang.name),
              supportedLocales: [for (final l in Lang.values) Locale(l.name)],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: !_inside ? const LoginPage() : !s.sync.hasDesk ? const FieldTabs() : s.api.person?.role == 'MANAGER' ? const ManagerTabs() : const SchoolTabs())));
}
