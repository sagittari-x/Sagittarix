/// The link between Sagitt.Dom and one sub's sagitt.puppy or sagitt.kitty:
/// the status model the Dom sees and the Dom's client (discovery, pairing,
/// status). The hub side lives in `SyncService` (`role: dom` devices).
///
/// Kept out of `sagittarix_core.dart` because it needs `dart:io`, and
/// because the sub apps have classes of the same names: they import it with
/// a prefix (`as dom`).
library;

export 'src/dom/dom_commands.dart';
export 'src/dom/dom_inbox.dart';
export 'src/dom/dom_inbox_card.dart';
export 'src/dom/dom_link.dart';
export 'src/dom/sub_status.dart';
