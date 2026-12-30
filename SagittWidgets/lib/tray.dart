// Tray menu: the few things needed at once. Everything else is in the
// settings panel it opens.
import 'package:tray_manager/tray_manager.dart';

import 'host.dart';
import 'win/hide_key.dart';

class WidgetsTray with TrayListener {
  WidgetsTray({required this.host, required this.onSettings, required this.onQuit});

  final WidgetsHost host;
  final void Function() onSettings;
  final Future<void> Function() onQuit;

  Future<void> start() async {
    trayManager.addListener(this);
    await trayManager.setIcon('assets/app/tray.ico');
    await trayManager.setToolTip('SagittWidgets');
  }

  /// Built right before it opens, so it always shows the current state.
  Future<void> _open() async {
    final store = host.store;
    final shortcut = hideKeyLabel(store.hideKey ?? defaultHideKey);
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: 'settings', label: 'Settings…'),
          MenuItem(key: 'stop', label: 'STOP'),
          MenuItem.separator(),
          MenuItem.checkbox(key: 'neutral', label: 'Neutral mode', checked: store.neutral),
          MenuItem.checkbox(
            key: 'hide',
            label: 'Hide all    $shortcut',
            checked: host.hidden.value,
          ),
          MenuItem.separator(),
          MenuItem(key: 'quit', label: 'Quit'),
        ],
      ),
    );
    await trayManager.popUpContextMenu();
  }

  @override
  void onTrayIconMouseDown() => _open();

  @override
  void onTrayIconRightMouseDown() => _open();

  @override
  Future<void> onTrayMenuItemClick(MenuItem menuItem) async {
    switch (menuItem.key) {
      case 'settings':
        onSettings();
      case 'stop':
        await host.stop();
      case 'neutral':
        await host.store.setNeutral(!host.store.neutral);
      case 'hide':
        host.hidden.value = !host.hidden.value;
      case 'quit':
        await trayManager.destroy();
        await onQuit();
    }
  }
}
