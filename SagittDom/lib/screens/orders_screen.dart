import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/dom_theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// The sub's task library: order one now, or line them up.
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  String _category = 'All';

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final categories = {
      'All',
      for (final task in dom.library) task.category,
    }.toList();
    final tasks = [
      for (final task in dom.library)
        if (_category == 'All' || task.category == _category) task,
    ];
    return DomPage(
      banner: const SectionBanner(
        art: 'card_orders',
        eyebrow: 'THEIR TASKS, YOUR ORDERS',
        title: 'Give orders',
        text:
            'Pick from your sub\'s own task library. Order one now, or queue '
            'them so the next task is yours, not the dice.',
      ),
      children: [
        const _ShowMeCard(),
        const _WatchCard(),
        const _TranceCard(),
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardTitle(
                'Queue',
                subtitle: dom.queue.isEmpty
                    ? 'Empty: the app draws at random'
                    : 'Your sub gets these in order',
              ),
              if (dom.queue.isEmpty)
                const Text(
                  'Nothing queued.',
                  style: TextStyle(color: SagittarixColors.muted),
                )
              else
                ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  onReorderItem: dom.moveInQueue,
                  children: [
                    for (final (i, task) in dom.queue.indexed)
                      ListTile(
                        key: ValueKey('$i-${task.id}'),
                        contentPadding: EdgeInsets.zero,
                        leading: ReorderableDragStartListener(
                          index: i,
                          child: const Icon(Icons.drag_indicator_rounded),
                        ),
                        title: Text('${i + 1}. ${task.title}'),
                        subtitle: Text(
                          '${task.category} · ${formatMinutesShort(task.minutes)}',
                        ),
                        trailing: IconButton(
                          tooltip: 'Remove',
                          onPressed: () => dom.removeFromQueue(i),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardTitle(
                'Their library',
                subtitle: '${tasks.length} tasks',
                trailing: GlassDropdown<String>(
                  value: _category,
                  items: {for (final c in categories) c: c},
                  onChanged: (value) => setState(() => _category = value),
                ),
              ),
              for (final task in tasks) _TaskRow(task: task),
            ],
          ),
        ),
      ],
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task});

  final SubTask task;

  @override
  Widget build(BuildContext context) {
    final dom = context.readDom;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: sagittarixGlass(radius: SagittarixShapes.smallRadius),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              AccentTag(label: task.category),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            task.description,
            style: const TextStyle(color: SagittarixColors.muted),
          ),
          const SizedBox(height: 4),
          Text(
            '${'●' * task.intensity}${'○' * (5 - task.intensity)} · '
            '${formatMinutesShort(task.minutes)} · ${task.xp} XP',
            style: TextStyle(color: accentLight(domAccent), fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () {
                  dom.assign(task);
                  orderNotice(context, '"${task.title}" is the order now.');
                },
                child: const Text('Order now'),
              ),
              OutlinedButton(
                onPressed: () {
                  dom.enqueue(task);
                  orderNotice(context, '"${task.title}" is in the queue.');
                },
                child: const Text('Add to queue'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String formatMinutesShort(int minutes) => minutes < 60
    ? '$minutes min'
    : '${(minutes / 60).toStringAsFixed(minutes % 60 == 0 ? 0 : 1)} h';

/// "Show me": the sub owes a picture, now.
class _ShowMeCard extends StatefulWidget {
  const _ShowMeCard();

  @override
  State<_ShowMeCard> createState() => _ShowMeCardState();
}

class _ShowMeCardState extends State<_ShowMeCard> {
  final _what = TextEditingController();
  bool _video = false;

  @override
  void dispose() {
    _what.dispose();
    super.dispose();
  }

  void _send(String what) {
    if (what.trim().isEmpty) return;
    if (_video) {
      context.readDom.demandVideo(what);
    } else {
      context.readDom.demandPhoto(what);
    }
    _what.clear();
    orderNotice(context, '${_video ? 'film it' : 'show me'}: $what');
  }

  @override
  Widget build(BuildContext context) {
    final sub = context.dom.sub;
    final presets = sub.app == SubApp.kitty
        ? const [
            'Your wet panties',
            'Your face after edging',
            'On your knees, mouth open',
            'What you are wearing right now',
            'Your toy, where it belongs',
          ]
        : const [
            'Your locked cage',
            'Your plug, in',
            'On your knees, mouth open',
            'What you are wearing right now',
            'Your outfit for today',
          ];
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Show me',
            subtitle:
                '${sub.name} owes you a ${_video ? 'video (up to a minute)' : 'picture'} '
                'the moment you ask. It shows up in History.',
          ),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.photo_camera_rounded),
                label: Text('Photo'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.videocam_rounded),
                label: Text('Video'),
              ),
            ],
            selected: {_video},
            onSelectionChanged: (value) => setState(() => _video = value.first),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in presets)
                ActionChip(label: Text(p), onPressed: () => _send(p)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _what,
                  decoration: const InputDecoration(
                    labelText: 'Or say exactly what',
                  ),
                  onSubmitted: _send,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => _send(_what.text),
                child: const Text('Demand'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Videos from the sub's own Library: order them to watch one now.
class _WatchCard extends StatelessWidget {
  const _WatchCard();

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    final videos = dom.media;
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Watch this',
            subtitle:
                "From ${dom.sub.name}'s own Library, favourites first. With "
                'funscript sync on, the toy plays along.',
          ),
          if (videos.isEmpty)
            const Text(
              'No videos yet. They show up once their Library has scanned its '
              'folders.',
              style: TextStyle(color: SagittarixColors.muted),
            ),
          for (final video in videos.take(30))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(
                Icons.play_circle_rounded,
                color: accentLight(domAccent),
              ),
              title: Text(video.title, overflow: TextOverflow.ellipsis),
              trailing: TextButton(
                onPressed: () {
                  dom.watchMedia(video);
                  orderNotice(context, 'watch ${video.title}');
                },
                child: const Text('Order'),
              ),
            ),
        ],
      ),
    );
  }
}

class _TranceCard extends StatefulWidget {
  const _TranceCard();

  @override
  State<_TranceCard> createState() => _TranceCardState();
}

class _TranceCardState extends State<_TranceCard> {
  final _mantra = TextEditingController();
  int _minutes = 10;

  @override
  void dispose() {
    _mantra.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dom = context.dom;
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Send them under',
            subtitle:
                "A trance session on ${dom.sub.name}'s app: slow spiral, "
                'their mantras in their ears, the toy breathing with them. '
                'They come back typing your mantra; you see how well.',
          ),
          SegmentedButton<int>(
            // No tick: with it "10 min" wraps onto two lines on a phone.
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 5, label: Text('5 min')),
              ButtonSegment(value: 10, label: Text('10 min')),
              ButtonSegment(value: 20, label: Text('20 min')),
              ButtonSegment(value: 30, label: Text('30 min')),
            ],
            selected: {_minutes},
            onSelectionChanged: (v) => setState(() => _minutes = v.first),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _mantra,
            decoration: const InputDecoration(
              labelText: 'Their mantra (optional)',
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () {
              dom.sendUnder(_minutes, _mantra.text);
              orderNotice(
                context,
                'go under for ${formatDomMinutes(_minutes)}',
              );
              _mantra.clear();
            },
            icon: const Icon(Icons.blur_on_rounded),
            label: const Text('Send under'),
          ),
        ],
      ),
    );
  }
}
