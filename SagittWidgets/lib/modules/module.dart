// A widget as the base sees it. The base knows nothing else about any of
// them; adding one means one file here and one line in all.dart.
import 'package:flutter/widgets.dart';

import '../data/ecosystem.dart';
import '../host.dart';
import '../module_data.dart';

export '../host.dart';
export '../module_data.dart';

/// Where a module's data comes from.
enum ModuleNeed {
  nothing('Works on its own'),
  app('Needs Puppy or Kitty'),
  dom('Needs Sagitt.Dom'),
  browser('Needs SagittBrowser');

  const ModuleNeed(this.label);
  final String label;
}

class WidgetModule {
  const WidgetModule({
    required this.id,
    required this.name,
    required this.about,
    required this.icon,
    required this.cols,
    required this.rows,
    required this.build,
    this.neutralName,
    this.need = ModuleNeed.nothing,
    this.color,
    this.alwaysFull = false,
    this.settings = const [],
  });

  /// Saved in layouts: never rename one.
  final String id;
  final String name;

  /// Shown instead of [name] in neutral mode; null = the name is harmless.
  final String? neutralName;

  /// One sentence for the settings panel.
  final String about;
  final IconData icon;

  /// Size in desktop icon cells.
  final int cols;
  final int rows;

  final Widget Function(ModuleContext c) build;
  final ModuleNeed need;

  /// Its own accent; null = the source app's.
  final Color? color;

  /// Looks the same in neutral mode (Stop).
  final bool alwaysFull;
  final List<ModuleSetting> settings;

  String nameIn({required bool neutral}) => neutral ? neutralName ?? name : name;
}

/// What a module gets to draw itself.
class ModuleContext {
  const ModuleContext({
    required this.host,
    required this.data,
    required this.neutral,
    required this.motion,
  });

  final WidgetsHost host;
  final ModuleData data;
  final bool neutral;
  final bool motion;

  EcosystemState get s => host.eco.value;
  Ecosystem get e => host.eco;
}
