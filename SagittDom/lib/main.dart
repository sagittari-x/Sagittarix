import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:sagittarix_core/widget_bridge.dart';

import 'app/dom_alerts.dart';
import 'app/dom_controller.dart';
import 'app/dom_theme.dart';
import 'screens/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await initSagittarixWindow();
  SagittarixComponent? store;
  try {
    store = await openSagittarixComponent('dom', name: 'Sagitt.Dom', version: 1);
  } catch (error) {
    // Without the database the pairing lasts until the app closes.
    debugPrint('Could not open the Sagittarix database: $error');
  }
  final controller = DomController(store: store)..startPolling();
  if (store != null && sagittarixDesktop) {
    // Lets SagittWidgets see that the Dom app runs and bring it forward.
    startWidgetPresence(
      store,
      app: 'dom',
      exe: Platform.resolvedExecutable,
      focus: showSagittarixWindow,
    );
  }
  runApp(SagittDomApp(controller: controller));
  styleSagittarixWindow();
}

class SagittDomApp extends StatefulWidget {
  const SagittDomApp({super.key, required this.controller});

  final DomController controller;

  @override
  State<SagittDomApp> createState() => _SagittDomAppState();
}

class _SagittDomAppState extends State<SagittDomApp>
    with WidgetsBindingObserver {
  late final _theme = buildDomTheme();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<String>? _notices;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _notices = widget.controller.notices.listen((text) {
      if (_inFront) {
        _showNotice(text);
      } else {
        unawaited(DomAlerts.show(text));
      }
    });
  }

  /// Whether the Dom is looking at the app right now.
  bool _inFront = true;

  void _showNotice(String text) =>
      _messenger.currentState?.showSnackBar(
        SnackBar(
          content: Text(text),
          persist: false,
          action: SnackBarAction(
            label: 'See',
            onPressed: () => widget.controller.go(Section.history),
          ),
        ),
      );

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inFront = state == AppLifecycleState.resumed;
    // Read the sub only while the Dom has the app in front of them.
    if (state == AppLifecycleState.resumed) {
      widget.controller.startPolling();
    } else if (state == AppLifecycleState.paused) {
      widget.controller.stopPolling();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_notices?.cancel());
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DomScope(
    controller: widget.controller,
    child: MaterialApp(
      title: 'Sagitt.Dom',
      scaffoldMessengerKey: _messenger,
      debugShowCheckedModeBanner: false,
      theme: _theme,
      builder: (context, child) {
        sagittarixMotion = !MediaQuery.of(context).disableAnimations;
        return child!;
      },
      home: const AppShell(),
    ),
  );
}
