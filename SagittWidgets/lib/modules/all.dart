// Every module there is. A new one needs its own file and a line here.
import '../grid.dart';
import '../layout_store.dart';
import 'denial.dart';
import 'dom_link.dart';
import 'edge.dart';
import 'inspection.dart';
import 'mantra.dart';
import 'module.dart';
import 'panic.dart';
import 'permission.dart';
import 'phrase.dart';
import 'progress.dart';
import 'slideshow.dart';
import 'spiral.dart';
import 'tasks.dart';
import 'timer.dart';

final allModules = <WidgetModule>[
  edgeModule,
  permissionModule,
  denialModule,
  inspectionModule,
  mantraModule,
  spiralModule,
  phraseModule,
  progressModule,
  tasksModule,
  timerModule,
  domLinkModule,
  slideshowModule,
  panicModule,
];

/// What 1.0 put on every desktop, anchored to the right edge.
List<SavedPlacement> layoutOfV1(GridSpec g) {
  final r = g.cols;
  return [
    (id: 'phrase', col: r - 8, row: 0),
    (id: 'progress', col: r - 4, row: 0),
    (id: 'panic', col: r - 1, row: 0),
    (id: 'timer', col: r - 2, row: 1),
    (id: 'tasks', col: r - 3, row: 2),
    (id: 'domLink', col: r - 7, row: 2),
    (id: 'slideshow', col: r - 10, row: 2),
  ];
}
