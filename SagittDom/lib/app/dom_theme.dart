import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import 'dom_controller.dart';

/// Sagitt.Dom's accent: crimson, where the subs' apps glow violet and pink.
const domAccent = Color(0xFFE11D48);

/// Width from which the app uses its desktop layout.
const domWideLayout = 860.0;

bool isWideLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= domWideLayout &&
    // A phone on its side is wide but too low for the side panel.
    MediaQuery.sizeOf(context).height >= 500;

double pagePadding(BuildContext context) => isWideLayout(context) ? 24 : 16;

/// The shared Sagittarix look in the Dom's colour.
ThemeData buildDomTheme() {
  sagittarixAccent = domAccent;
  final base = buildSagittarixTheme(domAccent);
  return base.copyWith(
    sliderTheme: SliderThemeData(
      activeTrackColor: accentLight(domAccent),
      thumbColor: accentLight(domAccent),
      overlayColor: domAccent.withValues(alpha: .15),
      inactiveTrackColor: const Color(0x1FFFFFFF),
      trackHeight: 3,
    ),
  );
}

/// Gives the screens the app's [DomController].
class DomScope extends InheritedNotifier<DomController> {
  const DomScope({
    super.key,
    required DomController controller,
    required super.child,
  }) : super(notifier: controller);

  static DomController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DomScope>()!.notifier!;

  static DomController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DomScope>()!.notifier!;
}

extension DomContext on BuildContext {
  DomController get dom => DomScope.of(this);
  DomController get readDom => DomScope.read(this);
}

String ago(DateTime at, DateTime now) {
  final d = now.difference(at);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

String countdown(Duration left) {
  if (left.isNegative) return 'time is up';
  final d = left.inDays, h = left.inHours % 24, m = left.inMinutes % 60;
  return d > 0 ? '${d}d ${h}h ${m}m' : '${h}h ${m}m';
}
