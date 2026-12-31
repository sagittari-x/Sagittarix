import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../data/library_store.dart';
import '../data/offline_library.dart';
import '../data/post_export.dart';
import '../models/booru_source.dart';

import 'package:sagittarix_core/sagittarix_core.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final t = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      children: [
        _Section(
          order: 1,
          title: 'Appearance',
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Animations and living backdrop'),
              subtitle: Text(
                'Glow, particles, lifting cards and transitions',
                style: t.bodySmall,
              ),
              value: store.animations,
              onChanged: (v) => store.animations = v,
            ),
            const SizedBox(height: 8),
            Text('Accent color', style: t.titleMedium),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final e in SagittarixColors.accentChoices.entries)
                  Tooltip(
                    message: e.key,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => store.accent = e.value,
                      child: AnimatedContainer(
                        duration: sxMs(220),
                        curve: Curves.easeOutBack,
                        width: store.accent == e.value ? 44 : 38,
                        height: store.accent == e.value ? 44 : 38,
                        decoration: BoxDecoration(
                          color: e.value,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: store.accent == e.value
                                ? Colors.white
                                : Colors.transparent,
                            width: 3,
                          ),
                          boxShadow: store.accent == e.value
                              ? accentGlow(e.value, .6, 14)
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'Thumbnail size: ${store.tileWidth.round()} px',
              style: t.titleMedium,
            ),
            Slider(
              min: 120,
              max: 420,
              divisions: 15,
              value: store.tileWidth,
              onChanged: (v) => store.tileWidth = v,
            ),
          ],
        ),
        _Section(
          order: 2,
          title: 'Browsing',
          children: [
            Text('Posts per page', style: t.titleMedium),
            const SizedBox(height: 4),
            Text('How many posts one results page loads.', style: t.bodySmall),
            const SizedBox(height: 12),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (final n in LibraryStore.pageSizes)
                  ButtonSegment(value: n, label: Text('$n')),
              ],
              selected: {store.pageSize},
              onSelectionChanged: (v) => store.pageSize = v.first,
            ),
          ],
        ),
        _Section(
          order: 3,
          title: 'Sources',
          trailing: TextButton.icon(
            onPressed: () => _addSource(context),
            icon: const Icon(Icons.add),
            label: const Text('Add source'),
          ),
          children: [
            DropdownButtonFormField<String>(
              // Rebuilt when the selection changes outside this field.
              key: ValueKey(store.primarySource.id),
              initialValue: store.primarySource.id,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Main service'),
              items: [
                for (final s in store.sources)
                  DropdownMenuItem(value: s.id, child: Text(s.name)),
              ],
              onChanged: (id) {
                final source = id == null ? null : store.findSource(id);
                if (source != null) store.primarySource = source;
              },
            ),
            const SizedBox(height: 6),
            Text(
              'When several sources in a Following folder have the same '
              'file, the copy from this one is shown.',
              style: t.bodySmall,
            ),
            const SizedBox(height: 8),
            for (final s in store.sources) _SourceTile(source: s),
          ],
        ),
        _Section(
          order: 4,
          title: 'Tag blacklist',
          trailing: TextButton.icon(
            onPressed: () => _addBlacklist(context),
            icon: const Icon(Icons.add),
            label: const Text('Add'),
          ),
          children: [
            if (store.blacklist.isEmpty)
              Text(
                'Empty. Posts with these tags are hidden on every source.',
                style: t.bodySmall,
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tag in store.blacklist)
                    InputChip(
                      label: Text(tag),
                      onDeleted: () => store.toggleBlacklist(tag),
                    ),
                ],
              ),
          ],
        ),
        _Section(
          order: 5,
          title: 'Search history',
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${store.history.length} saved searches',
                    style: t.bodySmall,
                  ),
                ),
                OutlinedButton(
                  onPressed: store.history.isEmpty ? null : store.clearHistory,
                  child: const Text('Clear'),
                ),
              ],
            ),
          ],
        ),
        if (!kIsWeb)
          _Section(
            order: 6,
            title: 'New posts',
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Notify me about new posts'),
                subtitle: Text(
                  store.alertsRefused
                      ? 'Android does not let this app notify you. Allow it in '
                            'the system settings, then turn this on again.'
                      : store.followed.isEmpty
                      ? 'Follow a tag first.'
                      : 'A notification appears only when one of your '
                            'followed tags gets new posts. Nothing stays in the notification bar.',
                ),
                value: store.newPostAlerts,
                onChanged: (v) => store.newPostAlerts = v,
              ),
              Row(
                children: [
                  const Expanded(child: Text('Notify at most every')),
                  DropdownButton<int>(
                    value:
                        LibraryStore.alertIntervals.contains(store.alertMinutes)
                        ? store.alertMinutes
                        : 30,
                    items: [
                      for (final m in LibraryStore.alertIntervals)
                        DropdownMenuItem(
                          value: m,
                          child: Text(m < 60 ? '$m min' : '${m ~/ 60} h'),
                        ),
                    ],
                    onChanged: store.newPostAlerts
                        ? (v) {
                            if (v != null) store.alertMinutes = v;
                          }
                        : null,
                  ),
                ],
              ),
            ],
          ),
        _Section(
          order: 6,
          title: 'Video',
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Play videos by themselves'),
              subtitle: const Text(
                'In the slideshow a playing video is watched to the end.',
              ),
              value: store.videoAutoplay,
              onChanged: (v) => store.videoAutoplay = v,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Start without sound'),
              value: store.videoMuted,
              onChanged: (v) => store.videoMuted = v,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Loop videos'),
              value: store.videoLoop,
              onChanged: (v) => store.videoLoop = v,
            ),
            Row(
              children: [
                const Expanded(child: Text('Speed')),
                DropdownButton<double>(
                  value: LibraryStore.videoSpeeds.contains(store.videoSpeed)
                      ? store.videoSpeed
                      : 1.0,
                  items: [
                    for (final v in LibraryStore.videoSpeeds)
                      DropdownMenuItem(value: v, child: Text('$v×')),
                  ],
                  onChanged: (v) {
                    if (v != null) store.videoSpeed = v;
                  },
                ),
              ],
            ),
          ],
        ),
        if (OfflineLibrary.instance case final offline?)
          _Section(
            order: 6,
            title: 'Offline',
            children: [_OfflineSettings(offline: offline)],
          ),
        if (!kIsWeb)
          _Section(
            order: 6,
            title: 'Library backup',
            children: [
              Text(
                'Favorites, followed tags, folders, the blacklist and saved '
                'searches in one file. API keys never go in. Importing adds '
                'what is missing and keeps everything you have.',
                style: t.bodySmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _exportLibrary(context),
                    icon: const Icon(Icons.file_upload_outlined),
                    label: const Text('Export'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _importLibrary(context),
                    icon: const Icon(Icons.file_download_outlined),
                    label: const Text('Import'),
                  ),
                ],
              ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'SagittBrowser · part of the Sagittarix ecosystem. Favorites, '
            'followed tags and custom sources are stored on this device and '
            'sync between your devices through sagitt.puppy.'
            '${kIsWeb ? '' : ' API keys are kept in the protected storage of '
                      'your system and sync between your devices encrypted.'}',
            style: t.bodySmall,
          ),
        ),
      ],
    );
  }

  Future<void> _exportLibrary(BuildContext context) async {
    final store = LibraryScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final target = await pickExportTarget();
      if (target == null) return;
      final now = DateTime.now();
      final name =
          'sagittbrowser-library-${now.year}-'
          '${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}.json';
      final temp = await target.tempFile(name);
      await temp.writeAsString(store.exportLibrary());
      await target.commit(temp, name);
      messenger.showSnackBar(
        SnackBar(content: Text('Saved $name in ${target.label}.')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _importLibrary(BuildContext context) async {
    final store = LibraryScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Library', extensions: ['json']),
        ],
      );
      if (file == null) return;
      final added = store.importLibrary(await file.readAsString());
      messenger.showSnackBar(
        SnackBar(content: Text('Imported, new favorites and tags: $added.')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e is FormatException
                ? 'That file is not a library export.'
                : 'Import failed: $e',
          ),
        ),
      );
    }
  }

  Future<void> _addBlacklist(BuildContext context) async {
    final store = LibraryScope.read(context);
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hide a tag'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'tag_name'),
          onSubmitted: (_) => Navigator.of(context).pop(true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    final tag = c.text.trim().replaceAll(' ', '_');
    if (ok == true && tag.isNotEmpty && !store.isBlacklisted(tag)) {
      store.toggleBlacklist(tag);
    }
  }

  Future<void> _addSource(BuildContext context) async {
    final store = LibraryScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final name = TextEditingController();
    final base = TextEditingController(text: 'https://');
    final api = TextEditingController();
    var engine = BooruEngine.gelbooru;
    String? nameError, baseError;
    String clean(String s) => s.trim().replaceFirst(RegExp(r'/+$'), '');
    bool validBase() => Uri.tryParse(clean(base.text))?.host.isNotEmpty == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) {
          void submit() {
            setLocal(() {
              nameError = name.text.trim().isEmpty ? 'Give it a name.' : null;
              baseError = validBase()
                  ? null
                  : 'Type the whole address of the site.';
            });
            if (nameError == null && baseError == null) {
              Navigator.of(context).pop(true);
            }
          }

          return AlertDialog(
            scrollable: true,
            title: const Text('New source'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    decoration: InputDecoration(
                      labelText: 'Name',
                      errorText: nameError,
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<BooruEngine>(
                    initialValue: engine,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'API type'),
                    items: [
                      for (final e in BooruEngine.values)
                        DropdownMenuItem(value: e, child: Text(e.label)),
                    ],
                    onChanged: (e) => setLocal(() => engine = e ?? engine),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: base,
                    decoration: InputDecoration(
                      labelText: 'Site address',
                      errorText: baseError,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: api,
                    decoration: const InputDecoration(
                      labelText: 'API address (optional, if different)',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(onPressed: submit, child: const Text('Add')),
            ],
          );
        },
      ),
    );
    final baseUrl = clean(base.text);
    final apiUrl = clean(api.text).isEmpty ? null : clean(api.text);
    if (ok == true) {
      final existing = store.sourceAtAddress(baseUrl, apiUrl);
      if (existing != null) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('This site is already added as ${existing.name}.'),
          ),
        );
        return;
      }
      store.addCustomSource(
        BooruSource(
          id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
          name: name.text.trim(),
          engine: engine,
          baseUrl: baseUrl,
          apiUrl: apiUrl,
        ),
      );
    }
  }
}

/// Offline folders on this device: unsorted favorites, progress, space.
class _OfflineSettings extends StatefulWidget {
  const _OfflineSettings({required this.offline});

  final OfflineLibrary offline;

  @override
  State<_OfflineSettings> createState() => _OfflineSettingsState();
}

class _OfflineSettingsState extends State<_OfflineSettings> {
  late Future<int> _bytes = widget.offline.bytesUsed();
  bool _wasDownloading = false;

  @override
  void initState() {
    super.initState();
    widget.offline.status.addListener(_onStatus);
  }

  @override
  void dispose() {
    widget.offline.status.removeListener(_onStatus);
    super.dispose();
  }

  void _onStatus() {
    final downloading = widget.offline.status.value.downloading;
    // Measure again once a pass ends.
    if (_wasDownloading && !downloading && mounted) {
      setState(() {
        _bytes = widget.offline.bytesUsed();
      });
    }
    _wasDownloading = downloading;
  }

  static String _size(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete offline files?'),
        content: const Text(
          'Every downloaded post is removed from this device and no folder '
          'is kept offline any more. Your favorites stay as they are.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.offline.clear();
    if (mounted) {
      setState(() {
        _bytes = widget.offline.bytesUsed();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final offline = widget.offline;
    return ListenableBuilder(
      listenable: Listenable.merge([offline, offline.status]),
      builder: (context, _) {
        final s = offline.status.value;
        final state = !offline.anyOffline
            ? 'No folder is kept offline. Open a favorites folder → ⋮ → '
                  'Keep offline on this device.'
            : s.downloading
            ? 'Downloading… ${s.present} of ${s.wanted} files.'
            : s.complete
            ? 'Everything is on this device (${s.wanted} files).'
            : '${s.present} of ${s.wanted} files on this device'
                  '${s.failed > 0 ? ', ${s.failed} failed: ${s.error ?? 'unknown error'}. They are retried on the next change' : ''}.';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Offline folders are downloaded in full (originals, videos and '
              'previews) and open without a connection. Only this device '
              'keeps them; the choice does not sync.',
              style: t.bodySmall,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Keep unsorted favorites offline'),
              value: offline.isOffline(null),
              onChanged: (v) => offline.setOffline(null, v),
            ),
            Text(state, style: t.bodySmall),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FutureBuilder<int>(
                    future: _bytes,
                    builder: (context, snap) => Text(
                      snap.hasData ? 'Uses ${_size(snap.data!)}' : '',
                      style: t.bodySmall,
                    ),
                  ),
                ),
                OutlinedButton(
                  onPressed: offline.anyOffline ? _clear : null,
                  child: const Text('Delete offline files'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.children,
    this.trailing,
    this.order = 0,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;
  final int order;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Reveal(
        order: order,
        child: GlassBox(
          blur: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                      boxShadow: accentGlow(accent, .9, 10),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      title.toUpperCase(),
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(letterSpacing: 1.4),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.source});

  final BooruSource source;

  @override
  Widget build(BuildContext context) {
    final store = LibraryScope.of(context);
    final creds = store.credentialsFor(source.id);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        creds.isSet ? Icons.key : Icons.key_off_outlined,
        color: creds.isSet ? Theme.of(context).colorScheme.primary : null,
      ),
      title: Text(source.name),
      subtitle: Text(
        '${source.baseUrl} · ${source.engine == BooruEngine.danbooru ? 'Danbooru' : 'Gelbooru 0.2'}'
        '${creds.isSet ? ' · API key saved' : ''}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'API credentials',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _editCredentials(context),
          ),
          if (!source.builtIn)
            IconButton(
              tooltip: 'Remove source',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _remove(context, store),
            ),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context, LibraryStore store) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${source.name}?'),
        content: const Text(
          'Favorites and tags from it stay, but nothing new loads.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure == true) store.removeCustomSource(source.id);
  }

  Future<void> _editCredentials(BuildContext context) async {
    final store = LibraryScope.read(context);
    final current = store.credentialsFor(source.id);
    final user = TextEditingController(text: current.user);
    final key = TextEditingController(text: current.apiKey);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('API credentials · ${source.name}'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (source.credentialsHint != null) ...[
                Text(
                  source.credentialsHint!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: user,
                decoration: InputDecoration(labelText: source.userFieldLabel),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: key,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'API key'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      store.setCredentials(
        source.id,
        SourceCredentials(user: user.text.trim(), apiKey: key.text.trim()),
      );
    }
  }
}
