/// The Library shared by the Sagittarix apps: a local, TikTok-style media
/// feed over the user's folders and shared collections, with funscript
/// playback.
///
/// Kept out of `sagittarix_core.dart` because it needs `dart:io` and the
/// media plugins.
library;

export 'src/library/library.dart';
export 'src/library/webdav.dart' show setWebDavLogin;
