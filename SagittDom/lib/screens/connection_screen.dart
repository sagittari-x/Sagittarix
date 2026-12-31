import 'package:flutter/material.dart';
import 'package:sagittarix_core/dom_link.dart' show DiscoveredSub, DomLinkError;
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/dom_controller.dart';
import '../app/dom_theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Pairing with the sub's sagitt.puppy or sagitt.kitty, the state of the
/// link, and what waits to be sent.
class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  List<DiscoveredSub>? _found;
  bool _searching = false;

  Future<void> _search(DomController dom) async {
    setState(() => _searching = true);
    final found = await dom.discover();
    if (!mounted) return;
    setState(() {
      _found = found;
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final now = DateTime.now();
    final link = dom.link;
    return DomPage(
      banner: const SectionBanner(
        art: 'card_connection',
        eyebrow: 'ON YOUR HOME NETWORK',
        title: 'Connection',
        text:
            'Your sub presses "Give my Dom control" in sagitt.puppy or '
            'sagitt.kitty and reads you a code. Everything between you is '
            'encrypted and never leaves your Wi-Fi.',
      ),
      children: [
        Columns(
          minWidth: 340,
          children: [
            if (link != null)
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CardTitle(
                      'You hold ${link.name}\'s leash',
                      subtitle:
                          '${link.app.appName} · ${link.address}'
                          '${dom.statusAt == null ? '' : ' · read ${ago(dom.statusAt!, now)}'}',
                      trailing: AccentTag(
                        label: dom.connected ? 'Live' : 'Out of reach',
                      ),
                    ),
                    if (dom.linkError != null) ...[
                      Text(
                        dom.linkError!,
                        style: const TextStyle(color: Color(0xFFFF8FA0)),
                      ),
                      const SizedBox(height: 6),
                    ],
                    const Text(
                      'Their app has to be open (or running in the tray on a '
                      'computer) for you to see them live. They can take '
                      'control back at any time, and their safeword always '
                      'wins.',
                      style: TextStyle(color: SagittarixColors.muted),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: dom.refresh,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Check on them now'),
                        ),
                        OutlinedButton(
                          onPressed: () => _forget(context, dom),
                          child: const Text('Forget this sub'),
                        ),
                      ],
                    ),
                  ],
                ),
              )
            else
              GlassSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CardTitle(
                      'No sub on a leash yet',
                      subtitle: 'You are looking at a demo sub',
                      trailing: AccentTag(label: 'Demo'),
                    ),
                    if (dom.linkError != null) ...[
                      Text(
                        dom.linkError!,
                        style: const TextStyle(color: Color(0xFFFF8FA0)),
                      ),
                      const SizedBox(height: 6),
                    ],
                    const Text(
                      'Everything you do here only changes the demo until '
                      'you pair a real sub.',
                      style: TextStyle(color: SagittarixColors.muted),
                    ),
                    const SizedBox(height: 8),
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Preview: sub is reachable'),
                        subtitle: const Text(
                          'Demo switch to see the app offline.',
                        ),
                        value: dom.connected,
                        onChanged: dom.setConnected,
                      ),
                    ),
                  ],
                ),
              ),
            GlassSurface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CardTitle(
                    link == null ? 'Pair your sub' : 'Pair a different sub',
                    subtitle: 'sagitt.puppy and sagitt.kitty on this Wi-Fi',
                  ),
                  FilledButton.icon(
                    onPressed: _searching ? null : () => _search(dom),
                    icon: _searching
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_find_rounded),
                    label: Text(
                      _searching ? 'Searching…' : 'Search the network',
                    ),
                  ),
                  if (_found != null && _found!.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Text(
                        'Nobody found. Your sub has to switch Sagitt.Dom on '
                        'in their app; or type the address they see there.',
                        style: TextStyle(color: SagittarixColors.muted),
                      ),
                    ),
                  for (final hub in _found ?? const <DiscoveredSub>[])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.devices_rounded,
                        color: accentLight(domAccent),
                      ),
                      title: Text(hub.name),
                      subtitle: Text('${hub.app.appName} · ${hub.address}'),
                      trailing: OutlinedButton(
                        onPressed: () => _pair(
                          context,
                          dom,
                          app: hub.app,
                          address: hub.address,
                          name: hub.name,
                        ),
                        child: const Text('Pair'),
                      ),
                    ),
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: () => _pair(context, dom),
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: const Text('Enter the address by hand'),
                  ),
                ],
              ),
            ),
          ],
        ),
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardTitle(
                'Waiting to be sent',
                subtitle: dom.outbox.isEmpty
                    ? 'Nothing waiting'
                    : dom.isDemo
                    ? 'Demo: nothing is sent'
                    : 'Goes out as soon as your sub can be reached',
              ),
              for (final command in dom.outbox)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.schedule_send_rounded,
                    color: accentLight(domAccent),
                  ),
                  title: Text(command.text),
                  subtitle: Text(ago(command.at, now)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pair(
    BuildContext context,
    DomController dom, {
    SubApp? app,
    String? address,
    String? name,
  }) async {
    final paired = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _PairDialog(dom: dom, app: app, address: address, name: name),
    );
    if (paired == true && context.mounted) {
      dom.go(Section.overview);
      demoNotice(context, '${dom.link?.name ?? 'Your sub'} is yours now.');
    }
  }

  Future<void> _forget(BuildContext context, DomController dom) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Forget ${dom.link?.name}?'),
        content: const Text(
          'You stop seeing them. To get them back they have to give you a '
          'new code.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep them'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Forget'),
          ),
        ],
      ),
    );
    if (sure == true) dom.forget();
  }
}

class _PairDialog extends StatefulWidget {
  const _PairDialog({required this.dom, this.app, this.address, this.name});

  final DomController dom;
  final SubApp? app;
  final String? address;
  final String? name;

  @override
  State<_PairDialog> createState() => _PairDialogState();
}

class _PairDialogState extends State<_PairDialog> {
  late SubApp _app = widget.app ?? SubApp.puppy;
  late final _address = TextEditingController(text: widget.address ?? '');
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_address.text.trim().isEmpty || _code.text.trim().isEmpty) {
      setState(() => _error = 'The address and the code, both.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.dom.pair(
        app: _app,
        address: _address.text,
        code: _code.text,
      );
      if (mounted) Navigator.pop(context, true);
    } on DomLinkError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              'That address does not work. Use the one on their screen, like '
              '192.168.1.20 or 192.168.1.20:47123.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final known = widget.address != null;
    return AlertDialog(
      scrollable: true,
      title: Text(known ? 'Pair with ${widget.name}' : 'Pair your sub'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Make them press "Give my Dom control" and read you the code.',
            ),
            const SizedBox(height: 12),
            if (!known) ...[
              SegmentedButton<SubApp>(
                segments: [
                  for (final app in SubApp.values)
                    ButtonSegment(value: app, label: Text(app.appName)),
                ],
                selected: {_app},
                onSelectionChanged: (value) =>
                    setState(() => _app = value.single),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _address,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Address',
                  hintText: '192.168.1.20 (or with :port)',
                ),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _code,
              autofocus: known,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Code',
                hintText: 'ABCDE-FGHIJ',
                errorText: _error,
                errorMaxLines: 4,
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Pairing…' : 'Take control'),
        ),
      ],
    );
  }
}
