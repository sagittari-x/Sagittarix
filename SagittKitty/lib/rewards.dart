part of 'main.dart';

// ---- Rewards & punishments -------------------------------------------------
// A pool of its own, separate from tasks: rewards (pleasure, orgasm, treats)
// and punishments (impact, denial, chores). Drawn by hand or automatically
// after a task, and kept on a "to do" list until marked done.

const _rewardKind = 'reward';
const _punishmentKind = 'punishment';

/// When an item can be drawn, so nothing breaks the rules of a denial session.
const _accessAny = 'any';
const _accessFree = 'free';
const _accessDenial = 'denial';
const _accessLabels = {
  _accessAny: 'Any time',
  _accessFree: 'Only outside denial',
  _accessDenial: 'Only during denial',
};

/// In a denial session right now (a wearable-only session doesn't count).
bool _inDenial(LocalAppData data) {
  final session = data.activeSession;
  return session != null && session.mode != 'Wearable only';
}

bool _accessFits(String access, bool denied) =>
    denied ? access != _accessFree : access != _accessDenial;

class RewardItem {
  const RewardItem({
    required this.id,
    required this.kind,
    required this.title,
    this.description = '',
    this.intensity = 2,
    this.minutes = 0,
    this.weight = 1,
    this.enabled = true,
    this.access = _accessAny,
  });

  final String id;

  /// [_accessAny], [_accessFree] (includes an orgasm) or [_accessDenial].
  final String access;

  /// [_rewardKind] or [_punishmentKind].
  final String kind;
  final String title;
  final String description;

  /// 1 (mild) … 5 (intense).
  final int intensity;

  /// How long it takes; 0 = no set time.
  final int minutes;
  final double weight;
  final bool enabled;

  bool get isReward => kind == _rewardKind;

  factory RewardItem.fromJson(Map<String, dynamic> json) => RewardItem(
    id: json['id'] as String? ?? _newId(),
    kind: json['kind'] == _punishmentKind ? _punishmentKind : _rewardKind,
    title: (json['title'] as String? ?? '').trim(),
    description: (json['description'] as String? ?? '').trim(),
    intensity: ((json['intensity'] as num?)?.toInt() ?? 2).clamp(1, 5),
    minutes: ((json['minutes'] as num?)?.toInt() ?? 0).clamp(0, 24 * 60),
    weight: ((json['weight'] as num?)?.toDouble() ?? 1).clamp(.01, 100),
    enabled: json['enabled'] as bool? ?? true,
    access: _accessLabels.containsKey(json['access'])
        ? json['access'] as String
        : _accessAny,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind,
    'access': access,
    'title': title,
    'description': description,
    'intensity': intensity,
    'minutes': minutes,
    'weight': weight,
    'enabled': enabled,
  };

  RewardItem copyWith({
    String? title,
    String? description,
    int? intensity,
    int? minutes,
    bool? enabled,
    String? access,
  }) => RewardItem(
    id: id,
    kind: kind,
    title: title ?? this.title,
    description: description ?? this.description,
    intensity: intensity ?? this.intensity,
    minutes: minutes ?? this.minutes,
    weight: weight,
    enabled: enabled ?? this.enabled,
    access: access ?? this.access,
  );
}

/// One drawn reward or punishment (a snapshot, so editing or deleting the
/// item later doesn't change what was drawn).
class RewardDraw {
  const RewardDraw({
    required this.at,
    required this.itemId,
    required this.kind,
    required this.title,
    this.description = '',
    this.minutes = 0,
    this.source = '',
    this.done = false,
  });

  final DateTime at;
  final String itemId;
  final String kind;
  final String title;
  final String description;
  final int minutes;

  /// Why it was drawn ("Drawn by hand", "Completed: …").
  final String source;
  final bool done;

  bool get isReward => kind == _rewardKind;

  factory RewardDraw.fromJson(Map<String, dynamic> json) => RewardDraw(
    at: DateTime.parse(json['at'] as String),
    itemId: json['item_id'] as String? ?? '',
    kind: json['kind'] == _punishmentKind ? _punishmentKind : _rewardKind,
    title: json['title'] as String? ?? '',
    description: json['description'] as String? ?? '',
    minutes: (json['minutes'] as num?)?.toInt() ?? 0,
    source: json['source'] as String? ?? '',
    done: json['done'] as bool? ?? false,
  );

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'item_id': itemId,
    'kind': kind,
    'title': title,
    'description': description,
    'minutes': minutes,
    'source': source,
    'done': done,
  };

  RewardDraw markDone() => RewardDraw(
    at: at,
    itemId: itemId,
    kind: kind,
    title: title,
    description: description,
    minutes: minutes,
    source: source,
    done: true,
  );
}

Future<List<RewardItem>> _starterRewards() async {
  final raw = jsonDecode(
    await rootBundle.loadString('assets/packs/rewards.json'),
  );
  return [
    for (final item in raw as List)
      RewardItem.fromJson({
        ...Map<String, dynamic>.from(item as Map),
        'id': _newId(),
      }),
  ];
}

/// Weighted random pick among enabled items of [kind] within the cap.
/// [minIntensity] prefers bigger items (falls back to any when none fit).
RewardItem? _pickReward(
  LocalAppData data,
  String kind, {
  int minIntensity = 1,
}) {
  final cap = kind == _rewardKind
      ? data.rewardMaxIntensity
      : data.punishMaxIntensity;
  final denied = _inDenial(data);
  final allowed = [
    for (final item in data.rewardItems)
      if (item.kind == kind &&
          item.enabled &&
          item.intensity <= cap &&
          _accessFits(item.access, denied))
        item,
  ];
  final strong = [
    for (final item in allowed)
      if (item.intensity >= minIntensity) item,
  ];
  final pool = strong.isNotEmpty ? strong : allowed;
  if (pool.isEmpty) return null;
  var roll =
      Random().nextDouble() * pool.fold<double>(0, (t, i) => t + i.weight);
  for (final item in pool) {
    roll -= item.weight;
    if (roll < 0) return item;
  }
  return pool.last;
}

/// Draws one item, puts it on the to-do list and shows it.
/// Returns false when nothing of that kind can be drawn.
Future<bool> _presentDraw(
  String kind,
  String source,
  void Function(LocalAppData) onSave, {
  int minIntensity = 1,
}) async {
  final current = _readData();
  final item = _pickReward(current, kind, minIntensity: minIntensity);
  if (item == null) return false;
  final draw = RewardDraw(
    at: DateTime.now(),
    itemId: item.id,
    kind: kind,
    title: item.title,
    description: item.description,
    minutes: item.minutes,
    source: source,
  );
  final draws = [...current.rewardDraws, draw];
  onSave(
    current.copyWith(
      rewardDraws: draws.length > 300
          ? draws.sublist(draws.length - 300)
          : draws,
    ),
  );
  final context = _navigatorKey.currentContext;
  if (context == null || !context.mounted) return true;
  final done = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => Theme(
      data: _buildTheme(_accent),
      child: _DrawDialog(draw: draw),
    ),
  );
  if (done == true) _markDrawDone(draw, onSave);
  return true;
}

void _markDrawDone(RewardDraw draw, void Function(LocalAppData) onSave) {
  final current = _readData();
  onSave(
    current.copyWith(
      rewardDraws: [
        for (final item in current.rewardDraws)
          item.at == draw.at && item.itemId == draw.itemId
              ? item.markDone()
              : item,
      ],
    ),
  );
}

/// After a task: maybe a reward (completed) or a punishment (skipped/expired).
Future<void> _autoDrawAfterTask(
  TaskItem task,
  TaskOutcome outcome,
  bool choseTaskReward,
  void Function(LocalAppData) onSave,
) async {
  final data = _readData();
  switch (outcome) {
    case TaskOutcome.completed:
      // Goals first: the task that reaches a goal earns the goal reward
      // (and no extra random one on top).
      final now = DateTime.now();
      final today = _serviceDayStart(now, data.serviceDayStartHour);
      var goalReward = false;
      if (data.goalRewardDaily &&
          data.dailyGoal > 0 &&
          _completedOnServiceDay(data, today) == data.dailyGoal) {
        goalReward = true;
        await _presentDraw(_rewardKind, 'Daily goal reached', onSave);
      }
      if (data.goalRewardWeekly &&
          data.weeklyGoal > 0 &&
          _currentWeekCompletions(data, now) == data.weeklyGoal) {
        goalReward = true;
        await _presentDraw(
          _rewardKind,
          'Weekly goal reached',
          onSave,
          minIntensity: 3,
        );
      }
      if (goalReward || choseTaskReward || data.rewardChance <= 0) return;
      if (Random().nextInt(100) >= data.rewardChance) return;
      await _presentDraw(_rewardKind, 'Completed: ${task.title}', onSave);
    case TaskOutcome.skipped:
      if (!data.punishSkipped) return;
      await _presentDraw(_punishmentKind, 'Skipped: ${task.title}', onSave);
    case TaskOutcome.expired:
      if (!data.punishExpired) return;
      await _presentDraw(_punishmentKind, 'Expired: ${task.title}', onSave);
  }
}

/// Once per service day: was yesterday's daily goal missed? Returns the day
/// to mark as checked, or null when it was already checked.
({String day, bool punish})? _missedDayCheck(LocalAppData data, DateTime now) {
  final today = _serviceDayStart(now, data.serviceDayStartHour);
  final yesterday = _addDays(today, -1);
  final key = _dayStamp(yesterday);
  if (data.goalCheckedDay == key) return null;
  // Only days after the first recorded task count (no punishment on day one).
  final started =
      data.history.isNotEmpty &&
      data.history
          .map((r) => _serviceDayStart(r.recordedAt, data.serviceDayStartHour))
          .reduce((a, b) => a.isBefore(b) ? a : b)
          .isBefore(today);
  final punish =
      data.punishMissedDay &&
      data.dailyGoal > 0 &&
      started &&
      !data.globalPause &&
      !_dayFrozen(data, yesterday) &&
      _completedOnServiceDay(data, yesterday) < data.dailyGoal;
  return (day: key, punish: punish);
}

class _DrawDialog extends StatelessWidget {
  const _DrawDialog({required this.draw});

  final RewardDraw draw;

  @override
  Widget build(BuildContext context) {
    final reward = draw.isReward;
    return AlertDialog(
      icon: Icon(
        reward ? Icons.card_giftcard_rounded : Icons.gavel_rounded,
        size: 40,
        color: reward ? _accent : _pink,
      ),
      title: Column(
        children: [
          Text(
            reward ? 'YOUR REWARD' : 'YOUR PUNISHMENT',
            style: TextStyle(
              color: reward ? _accent : _pink,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 6),
          Text(draw.title, textAlign: TextAlign.center),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (draw.description.isNotEmpty)
              Text(draw.description, textAlign: TextAlign.center),
            if (draw.minutes > 0) ...[
              const SizedBox(height: 10),
              _Tag(label: '${draw.minutes} min'),
            ],
            if (draw.source.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                draw.source,
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Later'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _RewardsView extends StatefulWidget {
  const _RewardsView({
    required this.data,
    required this.onSave,
    required this.onNotify,
  });

  final LocalAppData data;
  final ValueChanged<LocalAppData> onSave;
  final ValueChanged<String> onNotify;

  @override
  State<_RewardsView> createState() => _RewardsViewState();
}

class _RewardsViewState extends State<_RewardsView> {
  String _kind = _rewardKind;

  Future<void> _loadStarter() async {
    final pack = await _starterRewards();
    final current = _readData();
    final known = {
      for (final item in current.rewardItems)
        '${item.kind}|${item.title.toLowerCase()}',
    };
    final added = [
      for (final item in pack)
        if (!known.contains('${item.kind}|${item.title.toLowerCase()}')) item,
    ];
    // Items loaded from an older pack have no denial tag yet.
    final byTitle = {
      for (final item in pack) '${item.kind}|${item.title.toLowerCase()}': item,
    };
    var tagged = 0;
    final updated = [
      for (final item in current.rewardItems)
        () {
          final fresh = byTitle['${item.kind}|${item.title.toLowerCase()}'];
          if (fresh == null ||
              item.access != _accessAny ||
              fresh.access == _accessAny) {
            return item;
          }
          tagged++;
          return item.copyWith(
            access: fresh.access,
            description: fresh.description,
          );
        }(),
    ];
    widget.onSave(current.copyWith(rewardItems: [...updated, ...added]));
    widget.onNotify(
      added.isEmpty && tagged == 0
          ? 'The starter pack is already in your list.'
          : [
              if (added.isNotEmpty) 'Added ${added.length}',
              if (tagged > 0) 'tagged $tagged for denial',
            ].join(' · '),
    );
  }

  Future<void> _draw(String kind) async {
    final ok = await _presentDraw(kind, 'Drawn by hand', widget.onSave);
    if (!ok) {
      widget.onNotify(
        'Nothing to draw: add or enable some '
        '${kind == _rewardKind ? 'rewards' : 'punishments'} that work '
        '${_inDenial(_readData()) ? 'during denial' : 'outside denial'} '
        '(or raise the intensity limit).',
      );
    }
  }

  void _delete(RewardItem item) {
    final current = _readData();
    widget.onSave(
      current.copyWith(
        rewardItems: [
          for (final other in current.rewardItems)
            if (other.id != item.id) other,
        ],
      ),
    );
    _showUndo('Deleted “${item.title}”.', current, widget.onSave);
  }

  void _removeDraw(RewardDraw draw) {
    final current = _readData();
    widget.onSave(
      current.copyWith(
        rewardDraws: [
          for (final item in current.rewardDraws)
            if (!(item.at == draw.at && item.itemId == draw.itemId)) item,
        ],
      ),
    );
    _showUndo('Removed from the list.', current, widget.onSave);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final pending = [
      for (final draw in data.rewardDraws.reversed)
        if (!draw.done) draw,
    ];
    final recent = [
      for (final draw in data.rewardDraws.reversed)
        if (draw.done) draw,
    ].take(8).toList();
    final rewards = data.rewardItems.where((i) => i.isReward).length;
    final punishments = data.rewardItems.length - rewards;
    final shown = [
      for (final item in data.rewardItems)
        if (item.kind == _kind) item,
    ]..sort((a, b) => a.intensity.compareTo(b.intensity));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _PageIntro(
          eyebrow: 'REWARDS & PUNISHMENTS',
          title: 'Earn it or pay for it',
          description:
              'Two pools of their own: rewards (pleasure, orgasms, treats) and '
              'punishments (spanking, clamps, dildo chair, denial…). Draw one by hand '
              'or let tasks draw them for you.',
        ),
        const SizedBox(height: 18),
        _Surface(
          child: Row(
            children: [
              Icon(
                _inDenial(data) ? Icons.lock_rounded : Icons.lock_open_rounded,
                color: _inDenial(data) ? _accent : _muted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _inDenial(data)
                      ? 'In denial now: items that include an orgasm are not '
                            'drawn.'
                      : 'Not in denial: “Only during denial” items are '
                            'skipped.',
                  style: const TextStyle(color: _muted),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (pending.isNotEmpty) ...[
          _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'To do (${pending.length})',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                for (final draw in pending)
                  _DrawRow(
                    draw: draw,
                    onDone: () => _markDrawDone(draw, widget.onSave),
                    onRemove: () => _removeDraw(draw),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        _PanelPair(
          left: _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Draw now', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 6),
                const Text(
                  'A weighted random pick within your intensity limit.',
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: rewards == 0 ? null : () => _draw(_rewardKind),
                  icon: const Icon(Icons.card_giftcard_rounded),
                  label: const Text('Draw a reward'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: punishments == 0
                      ? null
                      : () => _draw(_punishmentKind),
                  icon: const Icon(Icons.gavel_rounded),
                  label: const Text('Draw a punishment'),
                ),
              ],
            ),
          ),
          right: _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Automatic',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Expanded(
                      child: Text('Reward after a completed task'),
                    ),
                    _GlassDropdown<int>(
                      value: data.rewardChance,
                      items: const {
                        0: 'Off',
                        10: '10% chance',
                        25: '25% chance',
                        50: '50% chance',
                        75: '75% chance',
                        100: 'Always',
                      },
                      onChanged: (value) => widget.onSave(
                        _readData().copyWith(rewardChance: value),
                      ),
                    ),
                  ],
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Punishment for a skipped task'),
                    value: data.punishSkipped,
                    onChanged: (value) => widget.onSave(
                      _readData().copyWith(punishSkipped: value),
                    ),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Punishment for an expired task'),
                    value: data.punishExpired,
                    onChanged: (value) => widget.onSave(
                      _readData().copyWith(punishExpired: value),
                    ),
                  ),
                ),
                const Divider(height: 18),
                for (final (title, value, apply) in [
                  (
                    'Reward for reaching the daily goal '
                        '(${data.dailyGoal} task${data.dailyGoal == 1 ? '' : 's'})',
                    data.goalRewardDaily,
                    (bool v) => _readData().copyWith(goalRewardDaily: v),
                  ),
                  (
                    'Bigger reward for the weekly goal '
                        '(${data.weeklyGoal} tasks)',
                    data.goalRewardWeekly,
                    (bool v) => _readData().copyWith(goalRewardWeekly: v),
                  ),
                  (
                    'Punishment for missing the daily goal',
                    data.punishMissedDay,
                    (bool v) => _readData().copyWith(punishMissedDay: v),
                  ),
                ])
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(title),
                      value: value,
                      onChanged: (v) => widget.onSave(apply(v)),
                    ),
                  ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Max intensity',
                      style: TextStyle(color: _muted),
                    ),
                    _GlassDropdown<int>(
                      value: data.rewardMaxIntensity,
                      items: {for (var n = 1; n <= 5; n++) n: 'Rewards ≤ $n'},
                      onChanged: (value) => widget.onSave(
                        _readData().copyWith(rewardMaxIntensity: value),
                      ),
                    ),
                    _GlassDropdown<int>(
                      value: data.punishMaxIntensity,
                      items: {
                        for (var n = 1; n <= 5; n++) n: 'Punishments ≤ $n',
                      },
                      onChanged: (value) => widget.onSave(
                        _readData().copyWith(punishMaxIntensity: value),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _PillTabs<String>(
                    value: _kind,
                    options: {
                      _rewardKind: 'Rewards ($rewards)',
                      _punishmentKind: 'Punishments ($punishments)',
                    },
                    onChanged: (value) => setState(() => _kind = value),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _showRewardEditor(
                          context,
                          kind: _kind,
                          onSave: widget.onSave,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(
                          _kind == _rewardKind
                              ? 'Add reward'
                              : 'Add punishment',
                        ),
                      ),
                      OutlinedButton(
                        onPressed: () => _showRewardImport(
                          context,
                          kind: _kind,
                          onSave: widget.onSave,
                          onNotify: widget.onNotify,
                        ),
                        child: const Text('Import JSON'),
                      ),
                      OutlinedButton(
                        onPressed: _loadStarter,
                        child: const Text('Add starter pack'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (shown.isEmpty)
                _EmptyState(
                  title: _kind == _rewardKind
                      ? 'No rewards yet'
                      : 'No punishments yet',
                  message:
                      'Add your own, import a JSON list, or start from the '
                      'built-in pack (${_kind == _rewardKind ? 'orgasms, toy sessions, treats' : 'spanking, pussy slaps, clamps, dildo chair, denial'}).',
                  actionLabel: 'Add starter pack',
                  onAction: _loadStarter,
                )
              else
                for (final item in shown)
                  _RewardRow(
                    item: item,
                    onToggle: (value) {
                      final current = _readData();
                      widget.onSave(
                        current.copyWith(
                          rewardItems: [
                            for (final other in current.rewardItems)
                              other.id == item.id
                                  ? other.copyWith(enabled: value)
                                  : other,
                          ],
                        ),
                      );
                    },
                    onEdit: () => _showRewardEditor(
                      context,
                      kind: item.kind,
                      existing: item,
                      onSave: widget.onSave,
                    ),
                    onDelete: () => _delete(item),
                  ),
            ],
          ),
        ),
        if (recent.isNotEmpty) ...[
          const SizedBox(height: 14),
          _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Recently done',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                for (final draw in recent)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          draw.isReward
                              ? Icons.card_giftcard_rounded
                              : Icons.gavel_rounded,
                          size: 18,
                          color: draw.isReward ? _accent : _pink,
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(draw.title)),
                        Text(
                          _formatDate(draw.at),
                          style: const TextStyle(color: _muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        const Text(
          'XP for completing a task and the XP penalty for letting it expire '
          'are set in each task’s editor.',
          style: TextStyle(color: _muted, fontSize: 12),
        ),
      ],
    );
  }
}

class _DrawRow extends StatelessWidget {
  const _DrawRow({
    required this.draw,
    required this.onDone,
    required this.onRemove,
  });

  final RewardDraw draw;
  final VoidCallback onDone;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Icon(
          draw.isReward ? Icons.card_giftcard_rounded : Icons.gavel_rounded,
          color: draw.isReward ? _accent : _pink,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(draw.title, style: Theme.of(context).textTheme.titleMedium),
              if (draw.description.isNotEmpty)
                Text(
                  draw.description,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              Text(
                [
                  if (draw.minutes > 0) '${draw.minutes} min',
                  if (draw.source.isNotEmpty) draw.source,
                  _formatDate(draw.at),
                ].join(' · '),
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Remove',
          onPressed: onRemove,
          icon: const Icon(Icons.close_rounded, size: 18),
        ),
        const SizedBox(width: 4),
        FilledButton(onPressed: onDone, child: const Text('Done')),
      ],
    ),
  );
}

class _RewardRow extends StatelessWidget {
  const _RewardRow({
    required this.item,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final RewardItem item;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: _glass,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _glassBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Opacity(
              opacity: item.enabled ? 1 : .5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (item.description.isNotEmpty)
                    Text(
                      item.description,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _Tag(label: 'Intensity ${item.intensity}'),
                      if (item.minutes > 0) _Tag(label: '${item.minutes} min'),
                      if (item.access != _accessAny)
                        _Tag(
                          label: item.access == _accessFree
                              ? 'Outside denial'
                              : 'During denial',
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Switch(value: item.enabled, onChanged: onToggle),
          PopupMenuButton<String>(
            tooltip: 'Actions',
            onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> _showRewardEditor(
  BuildContext context, {
  required String kind,
  required ValueChanged<LocalAppData> onSave,
  RewardItem? existing,
}) async {
  final title = TextEditingController(text: existing?.title ?? '');
  final description = TextEditingController(text: existing?.description ?? '');
  final minutes = TextEditingController(
    text: (existing?.minutes ?? 0) > 0 ? '${existing!.minutes}' : '',
  );
  var intensity = existing?.intensity ?? 2;
  var access = existing?.access ?? _accessAny;
  final reward = kind == _rewardKind;
  String? titleError;
  final result = await showDialog<RewardItem>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        scrollable: true,
        title: Text(
          existing != null
              ? 'Edit ${reward ? 'reward' : 'punishment'}'
              : reward
              ? 'New reward'
              : 'New punishment',
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: title,
                autofocus: true,
                decoration: InputDecoration(
                  errorText: titleError,
                  labelText: reward
                      ? 'Reward (e.g. Permission to cum)'
                      : 'Punishment (e.g. Spanking ×20)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: description,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Details (optional)',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Intensity'),
                  _GlassDropdown<int>(
                    value: intensity,
                    items: const {
                      1: '1 · mild',
                      2: '2',
                      3: '3',
                      4: '4',
                      5: '5 · intense',
                    },
                    onChanged: (value) =>
                        setDialogState(() => intensity = value),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Denial'),
                  _GlassDropdown<String>(
                    value: access,
                    items: _accessLabels,
                    onChanged: (value) => setDialogState(() => access = value),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  '“Only outside denial” for anything that includes an orgasm; '
                  '“Only during denial” for teasing and time changes.',
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: minutes,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Minutes (optional)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (title.text.trim().isEmpty) {
                setDialogState(() => titleError = 'Give it a name.');
                return;
              }
              final base =
                  existing ?? RewardItem(id: _newId(), kind: kind, title: '');
              Navigator.pop(
                dialogContext,
                base.copyWith(
                  title: title.text.trim(),
                  description: description.text.trim(),
                  intensity: intensity,
                  access: access,
                  minutes: (int.tryParse(minutes.text) ?? 0).clamp(0, 1440),
                ),
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (result == null) return;
  final current = _readData();
  onSave(
    current.copyWith(
      rewardItems: existing == null
          ? [...current.rewardItems, result]
          : [
              for (final item in current.rewardItems)
                item.id == result.id ? result : item,
            ],
    ),
  );
}

Future<void> _showRewardImport(
  BuildContext context, {
  required String kind,
  required ValueChanged<LocalAppData> onSave,
  required ValueChanged<String> onNotify,
}) async {
  final controller = TextEditingController();
  String? error;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        scrollable: true,
        title: const Text('Import rewards & punishments'),
        content: SizedBox(
          width: 540,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'A JSON array of objects with a "title". Optional: '
                '"kind" ("reward" or "punishment"; without it they become '
                '${kind == _rewardKind ? 'rewards' : 'punishments'}), '
                '"description", "intensity" (1–5), "minutes", "weight", '
                '"access" ("any", "free" = only outside denial, "denial" = '
                'only during denial). '
                'Items with a title you already have are skipped.',
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () async {
                  try {
                    final file = await FilePicker.pickFile(
                      type: FileType.custom,
                      allowedExtensions: const ['json', 'txt'],
                    );
                    if (file == null) return;
                    final bytes = await file.readAsBytes();
                    controller.text = utf8.decode(bytes, allowMalformed: true);
                  } on PlatformException catch (e) {
                    onNotify('Could not open the file picker: $e');
                  }
                },
                child: const Text('Choose JSON file…'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                minLines: 6,
                maxLines: 12,
                decoration: InputDecoration(
                  hintText:
                      '[{"kind":"punishment","title":"Spanking ×30",'
                      '"intensity":3,"minutes":5}]',
                  alignLabelWithHint: true,
                  errorText: error,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              try {
                final decoded = jsonDecode(controller.text);
                if (decoded is! List) {
                  throw const FormatException('Expected a JSON array.');
                }
                final current = _readData();
                final known = {
                  for (final item in current.rewardItems)
                    '${item.kind}|${item.title.toLowerCase()}',
                };
                final added = <RewardItem>[];
                var skipped = 0;
                for (final value in decoded) {
                  if (value is! Map || value['title'] is! String) {
                    skipped++;
                    continue;
                  }
                  final item = RewardItem.fromJson({
                    'kind': kind,
                    ...Map<String, dynamic>.from(value),
                    'id': _newId(),
                  });
                  final key = '${item.kind}|${item.title.toLowerCase()}';
                  if (item.title.isEmpty || !known.add(key)) {
                    skipped++;
                    continue;
                  }
                  added.add(item);
                }
                onSave(
                  current.copyWith(
                    rewardItems: [...current.rewardItems, ...added],
                  ),
                );
                Navigator.pop(dialogContext);
                onNotify(
                  'Imported ${added.length}'
                  '${skipped > 0 ? ' · skipped $skipped' : ''}.',
                );
              } on FormatException catch (e) {
                setDialogState(() => error = _jsonProblem(e));
              }
            },
            child: const Text('Import'),
          ),
        ],
      ),
    ),
  );
}
