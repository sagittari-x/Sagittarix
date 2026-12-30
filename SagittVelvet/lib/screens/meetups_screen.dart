import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/format.dart';
import '../app/scope.dart';
import '../app/velvet_theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/photo_view.dart';
import 'profile_screen.dart';

enum _Scope { all, myCity, mine }

class MeetupsScreen extends StatefulWidget {
  const MeetupsScreen({super.key});

  @override
  State<MeetupsScreen> createState() => _MeetupsScreenState();
}

class _MeetupsScreenState extends State<MeetupsScreen> {
  _Scope _scope = _Scope.all;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final me = repo.me;
    final meetups = repo.meetups
        .where(
          (m) => switch (_scope) {
            _Scope.all => true,
            _Scope.myCity => m.city == me.city,
            _Scope.mine => m.authorId == me.id,
          },
        )
        .toList();
    final padding = pagePadding(context);

    return ListView(
      padding: EdgeInsets.fromLTRB(padding, 8, padding, padding),
      children: [
        PageHeader(
          subtitle: 'Open invitations, no strings attached',
          trailing: FilledButton.icon(
            onPressed: () => _showComposer(context),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Post'),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          children: [
            for (final (scope, label) in [
              (_Scope.all, 'All'),
              (_Scope.myCity, me.city),
              (_Scope.mine, 'Mine'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _scope == scope,
                onSelected: (_) => setState(() => _scope = scope),
              ),
          ],
        ),
        const SizedBox(height: 24),
        if (meetups.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 48),
            child: EmptyState(
              image: VelvetArt.meetups,
              title: 'Nothing planned here',
              message: 'Post the first invitation.',
            ),
          )
        else
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: LayoutBuilder(
                builder: (context, box) {
                  final columns = box.maxWidth >= 760 ? 2 : 1;
                  final width = (box.maxWidth - (columns - 1) * 20) / columns;
                  return Wrap(
                    spacing: 20,
                    runSpacing: 20,
                    children: [
                      for (final (i, meetup) in meetups.indexed)
                        SizedBox(
                          width: width,
                          child: Reveal(
                            key: ValueKey(meetup.id),
                            order: i,
                            child: _MeetupCard(meetup: meetup),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  void _showComposer(BuildContext context) {
    showVelvetPanel<void>(
      context,
      title: 'New meetup',
      builder: (_) => const _MeetupComposer(),
    );
  }
}

class _MeetupCard extends StatelessWidget {
  const _MeetupCard({required this.meetup});

  final Meetup meetup;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final me = repo.me;
    final author = repo.profile(meetup.authorId);
    if (author == null) return const SizedBox.shrink();
    final theme = Theme.of(context).textTheme;
    final mine = author.id == me.id;
    final interested = meetup.interestedIds.contains(me.id);
    final accepted = meetup.acceptsAge(me.age);
    final count = meetup.interestedIds.length;

    return GlassBox(
      radius: velvetCardRadius,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 132,
              width: double.infinity,
              child: PhotoView(
                photo: VelvetPhoto.asset(
                  'assets/art/meetup_${meetup.kind.name}.jpg',
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => openProfile(context, author.id),
            child: Row(
              children: [
                ProfileAvatar(profile: author),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mine ? 'Your meetup' : '${author.nick}, ${author.age}',
                        style: theme.titleMedium,
                      ),
                      Text(
                        'Posted ${formatAgo(meetup.createdAt)}',
                        style: theme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(meetup.kind.label, style: theme.headlineSmall),
          const SizedBox(height: 8),
          Text(meetup.description),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              VelvetTag(meetup.city, icon: Icons.place_outlined),
              VelvetTag(
                '${formatDay(meetup.date)} · ${meetup.dayPart.label}',
                icon: Icons.schedule_outlined,
              ),
              VelvetTag(
                'Ages ${meetup.ageMin}–${meetup.ageMax}',
                icon: Icons.people_outline,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('Expecting: ${meetup.expectations}', style: theme.bodySmall),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  count == 1 ? '1 interested' : '$count interested',
                  style: theme.bodySmall,
                ),
              ),
              if (mine)
                TextButton.icon(
                  onPressed: () => repo.deleteMeetup(meetup.id),
                  icon: const Icon(Icons.delete_outline, size: 17),
                  label: const Text('Remove'),
                )
              else ...[
                IconButton(
                  tooltip: 'Start a private chat',
                  icon: const Icon(Icons.chat_bubble_outline, size: 19),
                  onPressed: () => context.readShell.openChat(author.id),
                ),
                const SizedBox(width: 4),
                Tooltip(
                  message: accepted
                      ? ''
                      : 'This invitation is for ages '
                            '${meetup.ageMin}–${meetup.ageMax}',
                  child: interested
                      ? OutlinedButton.icon(
                          onPressed: () => repo.toggleInterest(meetup.id),
                          icon: const Icon(
                            Icons.check,
                            size: 17,
                            color: VelvetColors.neon,
                          ),
                          label: const Text('Interested'),
                        )
                      : FilledButton(
                          onPressed: accepted
                              ? () => repo.toggleInterest(meetup.id)
                              : null,
                          child: const Text("I'm interested"),
                        ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _MeetupComposer extends StatefulWidget {
  const _MeetupComposer();

  @override
  State<_MeetupComposer> createState() => _MeetupComposerState();
}

class _MeetupComposerState extends State<_MeetupComposer> {
  final _form = GlobalKey<FormState>();
  final _expectations = TextEditingController();
  final _description = TextEditingController();
  MeetupKind _kind = MeetupKind.drinks;
  DayPart _dayPart = DayPart.evening;
  late String _city = context.readRepo.me.city;
  late DateTime _date = DateUtils.dateOnly(DateTime.now());
  RangeValues _ages = const RangeValues(25, 45);

  @override
  void dispose() {
    _expectations.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _publish() async {
    if (!_form.currentState!.validate()) return;
    final navigator = Navigator.of(context);
    await context.readRepo.publishMeetup(
      MeetupDraft(
        kind: _kind,
        city: _city,
        date: _date,
        dayPart: _dayPart,
        ageMin: _ages.start.round(),
        ageMax: _ages.end.round(),
        expectations: _expectations.text.trim(),
        description: _description.text.trim(),
      ),
    );
    navigator.pop();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Please fill this in' : null;

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
      children: [
        const SectionLabel('Kind of meetup'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kind in MeetupKind.values)
              ChoiceChip(
                label: Text(kind.label),
                selected: _kind == kind,
                onSelected: (_) => setState(() => _kind = kind),
              ),
          ],
        ),
        const SizedBox(height: 22),
        const SectionLabel('City'),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _city,
          items: [
            for (final city in velvetCities.keys)
              DropdownMenuItem(value: city, child: Text(city)),
          ],
          onChanged: (city) => setState(() => _city = city ?? _city),
        ),
        const SizedBox(height: 22),
        const SectionLabel('Preferred time'),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _pickDate,
          icon: const Icon(Icons.calendar_today_outlined, size: 16),
          label: Text(formatDay(_date)),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final part in DayPart.values)
              ChoiceChip(
                label: Text(part.label),
                selected: _dayPart == part,
                onSelected: (_) => setState(() => _dayPart = part),
              ),
          ],
        ),
        const SizedBox(height: 22),
        SectionLabel('Age range · ${_ages.start.round()}–${_ages.end.round()}'),
        RangeSlider(
          values: _ages,
          min: minimumAge.toDouble(),
          max: maximumAge.toDouble(),
          divisions: maximumAge - minimumAge,
          onChanged: (v) => setState(() => _ages = v),
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _expectations,
          maxLength: 80,
          validator: _required,
          decoration: const InputDecoration(labelText: 'Expectations'),
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _description,
          minLines: 3,
          maxLines: 5,
          maxLength: 280,
          validator: _required,
          decoration: const InputDecoration(labelText: 'Short description'),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _publish, child: const Text('Publish')),
      ],
    ),
  );
}
