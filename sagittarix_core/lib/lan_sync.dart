/// Device-to-device sync over the local network, shared by the Sagittarix
/// apps: three-way merging of an app's state, AES-GCM encryption, pairing
/// codes, the LAN remote and the sync service (client and desktop hub).
///
/// Kept out of `sagittarix_core.dart` because it needs `dart:io`.
library;

export 'src/sync/lan_sync.dart';
export 'src/sync/sync_service.dart';
export 'src/sync/dom_access_panel.dart';
export 'src/sync/sync_settings_panel.dart';
