import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_widgets/data/ecosystem.dart';
import 'package:sagitt_widgets/grid.dart';
import 'package:sagitt_widgets/layout_store.dart';
import 'package:sagitt_widgets/modules/module.dart';
import 'package:sagitt_widgets/ui/widget_shell.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

/// Points the store at a throwaway database for one test.
Future<void> useTempDatabase() async {
  debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  final dir = await Directory.systemTemp.createTemp('widgets_test');
  debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}t.db');
  debugDefaultTargetPlatformOverride = null;
}

/// A clock the test moves by hand.
class TestClock {
  TestClock(this.now);
  DateTime now;
  DateTime call() => now;
}

Future<WidgetsHost> openHost({
  bool Function()? busy,
  DateTime Function()? clock,
  int seed = 1,
}) async {
  final store = await LayoutStore.open();
  return WidgetsHost(
    store: store,
    eco: Ecosystem(store),
    busy: busy,
    clock: clock ?? DateTime.now,
    random: Random(seed),
  );
}

/// Shows one module at its real size and rebuilds it on every store change,
/// the way the desktop does.
Future<void> showModule(
  WidgetTester tester,
  WidgetModule m,
  WidgetsHost host, {
  bool motion = false,
  Size cell = const Size(110, 80),
}) => tester.pumpWidget(
  MaterialApp(
    home: Center(
      child: SizedBox(
        width: m.cols * cell.width - 2 * widgetMargin,
        height: m.rows * cell.height - 2 * widgetMargin,
        child: ListenableBuilder(
          listenable: Listenable.merge([host.store, host.eco, host.hidden]),
          builder: (_, _) => buildModule(
            m,
            ModuleContext(
              host: host,
              data: host.store.module(m.id),
              neutral: host.neutral,
              motion: motion,
            ),
          ),
        ),
      ),
    ),
  ),
);

/// Lets [seconds] one-second ticks pass.
Future<void> seconds(WidgetTester tester, int seconds) async {
  for (var i = 0; i < seconds; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}
