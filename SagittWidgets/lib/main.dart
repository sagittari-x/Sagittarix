import 'dart:async';
import 'dart:io' show exit;

import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:window_manager/window_manager.dart';

import 'data/ecosystem.dart';
import 'grid.dart';
import 'host.dart';
import 'layout_controller.dart';
import 'layout_store.dart';
import 'modules/all.dart';
import 'tray.dart';
import 'ui/desktop.dart';
import 'win/autostart.dart';
import 'win/desktop_window.dart';
import 'win/hide_key.dart';
import 'win/motion_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!claimSingleInstance()) exit(0);
  await windowManager.ensureInitialized();
  await windowManager.waitUntilReadyToShow(
    const WindowOptions(
      backgroundColor: Colors.transparent,
      skipTaskbar: true,
      titleBarStyle: TitleBarStyle.hidden,
    ),
    () async {
      await windowManager.setAsFrameless();
      await windowManager.show();
    },
  );
  await attachToDesktop();
  setRegion(const []); // nothing to click until widgets exist
  final store = await _openStore();
  final eco = Ecosystem(store)..start();
  final motion = MotionGate()..start();
  final host = WidgetsHost(store: store, eco: eco, busy: userBusy);

  // A desktop nobody has filled yet: show where the widgets are.
  final firstStart = store.load() == null && !store.fromV1;
  final layout = LayoutController(
    store,
    _readGrid(),
    allModules,
    layoutOfV1: layoutOfV1,
  );

  // The app works in logical pixels; the window region is physical.
  List<Rect>? lastRegion = const [];
  void clip(List<Rect>? rects) {
    lastRegion = rects;
    final k = dpiScale();
    setRegion(
      rects == null
          ? null
          : [
              for (final r in rects)
                Rect.fromLTRB(r.left * k, r.top * k, r.right * k, r.bottom * k),
            ],
    );
  }

  void applyLayer() => setLayer(
    host.panel.value != null
        ? WindowLayer.panel
        : host.hidden.value
        ? WindowLayer.hidden
        : host.summoned.value != null
        ? WindowLayer.call
        : WindowLayer.desktop,
  );
  Listenable.merge([host.panel, host.hidden, host.summoned]).addListener(applyLayer);

  explorerRestarted().listen((_) async {
    await attachToDesktop();
    clip(lastRegion);
  });

  // Resolution, DPI or icon spacing may change while running (dock, RDP,
  // projector): the widgets reflow onto the new grid.
  Timer.periodic(const Duration(seconds: 2), (_) async {
    final now = _readGrid();
    if (now.sameAs(layout.grid)) return;
    await attachToDesktop(); // resize the window to the new work area
    layout.grid = now;
  });

  final hideKey = HideKey(store, () => host.hidden.value = !host.hidden.value);
  await hideKey.start();
  await WidgetsTray(
    host: host,
    onSettings: () {
      host.panel.value ??= panelWidgets;
      raisePanel();
    },
    onQuit: () async {
      await hideKey.stop();
      exit(0);
    },
  ).start();

  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      theme: buildSagittarixTheme(),
      home: Material(
        type: MaterialType.transparency,
        child: Desktop(
          host: host,
          layout: layout,
          motion: motion,
          onRegion: clip,
          escapeDown: escapeDown,
          system: (
            startsWithWindows: startsWithWindows,
            setStartWithWindows: setStartWithWindows,
            setHideKey: hideKey.change,
          ),
        ),
      ),
    ),
  );
  if (firstStart) host.panel.value = panelWidgets;
}

GridSpec _readGrid() {
  final k = dpiScale();
  final area = workArea();
  final cell = iconCell();
  return GridSpec.fromArea(
    Rect.fromLTWH(0, 0, area.width / k, area.height / k),
    Size(cell.width / k, cell.height / k),
  );
}

/// A locked or broken database must not crash the app: retry until it opens.
Future<LayoutStore> _openStore() async {
  while (true) {
    try {
      return await LayoutStore.open();
    } catch (error) {
      debugPrint('Sagittarix database not available yet: $error');
      await Future<void>.delayed(const Duration(seconds: 5));
    }
  }
}
