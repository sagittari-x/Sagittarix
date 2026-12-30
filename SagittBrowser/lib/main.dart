import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'data/follow_alerts.dart';
import 'data/library_storage.dart';
import 'data/library_store.dart';
import 'data/offline_library.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

import 'screens/app_shell.dart';
import 'screens/shell_navigation.dart';
import 'widgets/cover_image.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    MediaKit.ensureInitialized();
  } catch (e) {
    // Video playback is optional; the rest of the app works without it.
    debugPrint('SagittBrowser: video playback is unavailable: $e');
  }
  await initSagittarixWindow();
  final store = await LibraryStore.load(
    publisher: const SagittarixSharePublisher(),
    sync: const SagittarixLibrarySync(),
    vault: kIsWeb ? null : const SecureCredentialVault(),
    // The shared Sagittarix database; earlier data moves in on first start.
    storage: await LibraryStorage.open(),
  );
  // Shared favorites folders show up in sagitt.puppy's Library.
  store.startSharing();
  // Covers of deleted folders, or covers that were changed, are dropped.
  CoverCache.prune(store.coverPosts);
  // New posts in followed tags are checked by a system task on Android.
  await FollowAlerts.initBackground();
  // Offline folders keep downloading in the background.
  unawaited(OfflineLibrary.start(store));
  runApp(SagittBrowserApp(store: store));
  styleSagittarixWindow();
}

class SagittBrowserApp extends StatefulWidget {
  const SagittBrowserApp({super.key, required this.store});

  final LibraryStore store;

  @override
  State<SagittBrowserApp> createState() => _SagittBrowserAppState();
}

class _SagittBrowserAppState extends State<SagittBrowserApp>
    with WidgetsBindingObserver {
  // Above MaterialApp so full-screen routes (post viewer) can reach it.
  final _navigation = ShellNavigation();

  /// New posts in followed tags, announced while the app is in the
  /// background.
  late final _alerts = FollowAlerts(
    store,
    onOpen: () => _navigation.select(AppSection.following),
  );

  LibraryStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // On desktop sagitt.puppy can deliver changes while this app is open; on
    // a phone they are picked up when the app comes back.
    final desktop =
        !kIsWeb &&
        defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS;
    store.startDeviceSync(poll: desktop);
    if (!kIsWeb) _alerts.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _alerts.inFront = state == AppLifecycleState.resumed;
    // Leaving: hand over changes. Returning: take what was synced meanwhile.
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      store.seen.flush();
      store.syncDevices();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _alerts.dispose();
    _navigation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LibraryScope(
    store: store,
    child: ShellScope(
      navigation: _navigation,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) => MaterialApp(
          title: 'SagittBrowser',
          debugShowCheckedModeBanner: false,
          theme: buildSagittarixTheme(store.accent),
          builder: (context, child) {
            sagittarixMotion =
                store.animations && !MediaQuery.of(context).disableAnimations;
            return child!;
          },
          home: const AppShell(),
        ),
      ),
    ),
  );
}
