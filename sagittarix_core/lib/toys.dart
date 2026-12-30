/// Toy control shared by the Sagittarix apps: Lovense Remote (Game Mode) and
/// Intiface Central behind one [ToyHub] interface.
///
/// Kept out of `sagittarix_core.dart` because it needs `dart:io` sockets,
/// which apps built only for the web have no use for.
library;

export 'src/toys/funscript.dart';
export 'src/toys/intiface_hub.dart';
export 'src/toys/lovense_hub.dart';
export 'src/toys/toy_hub.dart';
export 'src/toys/toy_panels.dart';
export 'src/toys/toy_safety.dart';
