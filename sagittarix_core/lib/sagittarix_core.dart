/// Shared core of the Sagittarix ecosystem.
///
/// Every Sagittarix app depends on this package by path
/// (`sagittarix_core: {path: ../sagittarix_core}`) and imports only this file.
library;

export 'src/shared/shared_collection.dart';
export 'src/shared/shared_profile_card.dart';
export 'src/shared/sync_document.dart';
export 'src/store/android_shared_bridge.dart' show keepScreenOn, requestMediaAccess;
export 'src/store/sagittarix_store.dart';
export 'src/ui/sagittarix_profile_card.dart';
export 'src/ui/activity_heatmap.dart';
export 'src/ui/neutral_launcher.dart';
export 'src/ui/sagittarix_kit.dart';
export 'src/ui/sagittarix_theme.dart';
