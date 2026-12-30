// The settings panel. Every change applies at once; there is nothing to
// save. Drawn inside the widgets window, whose region ends at the panel's
// edge: no menus or dialogs that could stick out.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../layout_controller.dart';
import '../layout_store.dart';
import '../modules/module.dart';
import '../win/hide_key.dart';
import 'just_stopped.dart';
import 'widget_shell.dart';

/// Settings that live in Windows, not in the store.
typedef SystemSettings = ({
  Future<bool> Function() startsWithWindows,
  Future<void> Function(bool on) setStartWithWindows,

  /// False when another app already uses the shortcut.
  Future<bool> Function(SavedHotKey k) setHideKey,
});

class SettingsPanel extends StatelessWidget {
  const SettingsPanel({
    super.key,
    required this.host,
    required this.layout,
    required this.system,
    required this.page,
    required this.onMove,
    required this.onMoved,
  });

  final WidgetsHost host;
  final LayoutController layout;
  final SystemSettings system;

  /// [WidgetsHost.panel]: a module id, [panelWidgets] or [panelGeneral].
  final String page;
  final void Function(Offset delta) onMove;
  final VoidCallback onMoved;

  void _close() => host.panel.value = null;

  @override
  Widget build(BuildContext context) {
    final accent = Color(
      host.eco.value.app?.accent ?? SagittarixColors.defaultAccent.toARGB32(),
    );
    return Theme(
      data: buildSagittarixTheme(accent),
      child: FocusScope(
        autofocus: true,
        onKeyEvent: (_, e) {
          if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) {
            return KeyEventResult.ignored;
          }
          _close();
          return KeyEventResult.handled;
        },
        child: FrostedPanel(
          radius: SagittarixShapes.radius,
          tint: const Color(0xF50B0A12),
          border: Border.all(color: accent.withValues(alpha: .4)),
          child: Material(
            type: MaterialType.transparency,
            child: ListenableBuilder(
              listenable: Listenable.merge([host.store, host.eco, layout]),
              builder: (context, _) => Column(
                children: [
                  _header(accent),
                  const Divider(height: 1),
                  Expanded(
                    child: page == panelGeneral
                        ? _General(host: host, layout: layout, system: system)
                        : _Widgets(host: host, layout: layout, selected: page),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(Color accent) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
    child: Row(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: (d) => onMove(d.delta),
            onPanEnd: (_) => onMoved(),
            onPanCancel: onMoved,
            child: MouseRegion(
              cursor: SystemMouseCursors.move,
              child: SizedBox(
                height: 40,
                child: Row(
                  children: [
                    Icon(Icons.widgets_outlined, size: 20, color: accentLight(accent)),
                    const SizedBox(width: 10),
                    const Text(
                      'SagittWidgets',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        PillTabs<bool>(
          value: page == panelGeneral,
          options: const {false: 'Widgets', true: 'General'},
          onChanged: (general) =>
              host.panel.value = general ? panelGeneral : panelWidgets,
        ),
        const SizedBox(width: 12),
        JustStopped(
          host: host,
          builder: (_, stopped) => TextButton.icon(
            onPressed: host.stop,
            style: TextButton.styleFrom(foregroundColor: panicColor),
            icon: Icon(
              stopped ? Icons.check_rounded : Icons.dangerous_outlined,
              size: 18,
            ),
            label: Text(stopped ? 'STOPPED' : 'STOP'),
          ),
        ),
        IconButton(
          onPressed: _close,
          icon: const Icon(Icons.close_rounded, size: 20, semanticLabel: 'Close'),
        ),
      ],
    ),
  );
}

/// The list of modules and the settings of the chosen one.
class _Widgets extends StatefulWidget {
  const _Widgets({required this.host, required this.layout, required this.selected});

  final WidgetsHost host;
  final LayoutController layout;
  final String selected;

  @override
  State<_Widgets> createState() => _WidgetsState();
}

class _WidgetsState extends State<_Widgets> {
  /// The module that found no room.
  String? _noRoom;

  void _toggle(WidgetModule m, bool on) {
    final layout = widget.layout;
    if (on) {
      final added = layout.add(m);
      setState(() => _noRoom = added ? null : m.id);
    } else {
      layout.remove(m.id);
      setState(() => _noRoom = null);
    }
    widget.host.panel.value = m.id;
  }

  @override
  Widget build(BuildContext context) {
    final modules = widget.layout.modules;
    final selected =
        modules.where((m) => m.id == widget.selected).firstOrNull ?? modules.first;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 340,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [for (final m in modules) _row(m, m.id == selected.id)],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(child: _details(selected)),
      ],
    );
  }

  Widget _row(WidgetModule m, bool selected) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      key: ValueKey('module:${m.id}'),
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? accent.withValues(alpha: .16) : Colors.transparent,
        borderRadius: SagittarixShapes.smallRadius,
        child: InkWell(
          borderRadius: SagittarixShapes.smallRadius,
          onTap: () => widget.host.panel.value = m.id,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Icon(m.icon, size: 20, color: m.color ?? accentLight(accent)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    m.nameIn(neutral: widget.host.neutral),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                MutedText('${m.cols}×${m.rows}', size: 12),
                const SizedBox(width: 8),
                Semantics(
                  container: true,
                  label: 'Show ${m.nameIn(neutral: widget.host.neutral)}',
                  child: Switch(
                    value: widget.layout.isAdded(m.id),
                    onChanged: (on) => _toggle(m, on),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _details(WidgetModule m) {
    final layout = widget.layout;
    final neutral = widget.host.neutral;
    final data = widget.host.store.module(m.id);
    final noRoom =
        _noRoom == m.id || (layout.isAdded(m.id) && !layout.isShown(m.id));
    return ListView(
      key: ValueKey(m.id),
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          m.nameIn(neutral: neutral),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (!neutral) ...[
          const SizedBox(height: 4),
          Text(m.about, style: const TextStyle(color: SagittarixColors.muted)),
        ],
        const SizedBox(height: 4),
        MutedText(m.need.label, size: 12),
        if (noRoom)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'No room on the desktop',
              style: TextStyle(color: panicColor, fontWeight: FontWeight.w700),
            ),
          ),
        const SizedBox(height: 20),
        for (final s in m.settings)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: switch (s) {
              final NumberSetting s => _NumberField(s, data),
              final TextsSetting s when neutral => MutedText(
                '${s.label}: hidden in neutral mode',
                size: 12,
              ),
              final TextsSetting s => _TextsField(s, data),
            },
          ),
      ],
    );
  }
}

class _NumberField extends StatefulWidget {
  const _NumberField(this.setting, this.data);

  final NumberSetting setting;
  final ModuleData data;

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  /// The value under the finger; written when the slider is let go.
  double? _dragged;

  @override
  Widget build(BuildContext context) {
    final s = widget.setting;
    final value = _dragged ?? widget.data.number(s).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(s.label)),
            Text(
              '${value.round()}${s.unit}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        Slider(
          min: s.min.toDouble(),
          max: s.max.toDouble(),
          divisions: s.max - s.min,
          value: value,
          semanticFormatterCallback: (v) => '${s.label}: ${v.round()}${s.unit}',
          onChanged: (v) => setState(() => _dragged = v),
          onChangeEnd: (v) {
            widget.data.put({s.key: v.round()});
            setState(() => _dragged = null);
          },
        ),
      ],
    );
  }
}

/// One text per line; an empty field means the built-in ones.
class _TextsField extends StatefulWidget {
  const _TextsField(this.setting, this.data);

  final TextsSetting setting;
  final ModuleData data;

  @override
  State<_TextsField> createState() => _TextsFieldState();
}

class _TextsFieldState extends State<_TextsField> {
  late final _text = TextEditingController(
    text: widget.data.texts(widget.setting).join('\n'),
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.setting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('${s.label}, one per line')),
            TextButton(
              onPressed: () {
                _text.text = s.fallback.join('\n');
                widget.data.put({s.key: null});
              },
              child: const Text('Restore'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _text,
          minLines: 5,
          maxLines: 9,
          style: const TextStyle(fontSize: 13),
          onChanged: (t) => widget.data.put({s.key: t.split('\n')}),
        ),
      ],
    );
  }
}

class _General extends StatefulWidget {
  const _General({required this.host, required this.layout, required this.system});

  final WidgetsHost host;
  final LayoutController layout;
  final SystemSettings system;

  @override
  State<_General> createState() => _GeneralState();
}

class _GeneralState extends State<_General> {
  bool? _autostart;

  @override
  void initState() {
    super.initState();
    _readAutostart();
  }

  Future<void> _readAutostart() async {
    final on = await widget.system.startsWithWindows();
    if (mounted) setState(() => _autostart = on);
  }

  Widget _line(String label, Widget control, {String? note}) => Padding(
    key: ValueKey(label),
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              if (note != null) MutedText(note, size: 12),
            ],
          ),
        ),
        Semantics(container: true, label: label, child: control),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final host = widget.host;
    final store = host.store;
    final app = host.eco.value.app;
    final appName = app?.app == 'kitty' ? 'Kitty' : 'Puppy';
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      children: [
        _line(
          'Start with Windows',
          Switch(
            value: _autostart ?? false,
            onChanged: _autostart == null
                ? null
                : (on) async {
                    await widget.system.setStartWithWindows(on);
                    await _readAutostart(); // what Windows really has now
                  },
          ),
        ),
        _line(
          'Neutral mode',
          Switch(value: store.neutral, onChanged: store.setNeutral),
          note: (app?.neutral ?? false)
              ? 'On in $appName, so the widgets are neutral too'
              : 'Hides names and texts nobody else should see',
        ),
        _line(
          'Animations',
          Switch(value: store.motion, onChanged: store.setMotion),
          note: 'Off by itself on battery and in full screen',
        ),
        _line(
          'Hide all widgets',
          _HideKeyField(current: store.hideKey ?? defaultHideKey, set: widget.system.setHideKey),
          note: 'Works everywhere in Windows',
        ),
        _line(
          'Data from',
          PillTabs<String>(
            value: store.source ?? app?.app ?? 'puppy',
            options: const {'puppy': 'Puppy', 'kitty': 'Kitty'},
            onChanged: (id) async {
              await store.setSource(id);
              await host.eco.refresh();
            },
          ),
        ),
        _line(
          'Layout',
          OutlinedButton(
            onPressed: widget.layout.tidy,
            child: const Text('Tidy up the layout'),
          ),
          note: 'Moves your widgets to the top right corner',
        ),
      ],
    );
  }
}

class _HideKeyField extends StatefulWidget {
  const _HideKeyField({required this.current, required this.set});

  final SavedHotKey current;
  final Future<bool> Function(SavedHotKey k) set;

  @override
  State<_HideKeyField> createState() => _HideKeyFieldState();
}

class _HideKeyFieldState extends State<_HideKeyField> {
  final _focus = FocusNode();
  bool _recording = false;
  String? _taken;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (!_recording) return KeyEventResult.ignored;
    if (e is KeyDownEvent) {
      if (e.logicalKey == LogicalKeyboardKey.escape) {
        setState(() => _recording = false);
      } else if (hideKeyFrom(
            e.physicalKey,
            HardwareKeyboard.instance.physicalKeysPressed,
          )
          case final k?) {
        setState(() => _recording = false);
        widget.set(k).then((ok) {
          if (mounted) setState(() => _taken = ok ? null : hideKeyLabel(k));
        });
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (_taken case final label?)
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Text(
            'Another app uses $label',
            style: const TextStyle(color: panicColor, fontSize: 12),
          ),
        ),
      Focus(
        focusNode: _focus,
        onKeyEvent: _onKey,
        onFocusChange: (has) {
          if (!has && _recording) setState(() => _recording = false);
        },
        child: OutlinedButton(
          onPressed: () {
            _focus.requestFocus();
            setState(() {
              _recording = true;
              _taken = null;
            });
          },
          child: Text(
            _recording ? 'Press the new shortcut' : hideKeyLabel(widget.current),
          ),
        ),
      ),
    ],
  );
}
