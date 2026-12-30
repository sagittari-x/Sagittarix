import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/scope.dart';
import '../app/velvet_theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/photo_view.dart';
import 'profile_screen.dart';

class _AccountPage extends StatelessWidget {
  const _AccountPage({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      pagePadding(context),
      8,
      pagePadding(context),
      pagePadding(context),
    ),
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

class MyProfileScreen extends StatefulWidget {
  const MyProfileScreen({super.key});

  @override
  State<MyProfileScreen> createState() => _MyProfileScreenState();
}

class _MyProfileScreenState extends State<MyProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final Profile _initial = context.readRepo.me;
  late final _nick = TextEditingController(text: _initial.nick);
  late final _age = TextEditingController(text: '${_initial.age}');
  late final _about = TextEditingController(text: _initial.about);
  late final _expectations = TextEditingController(text: _initial.expectations);
  late final _interests = TextEditingController(
    text: _initial.interests.join(', '),
  );
  late String _city = _initial.city;
  late Gender _gender = _initial.gender;
  late SexualOrientation _orientation = _initial.orientation;
  late Availability _availability = _initial.availability;
  late Set<ConnectionType> _lookingFor = {..._initial.lookingFor};

  /// Null stands for "rather not say".
  late KinkRole? _role = _initial.role;
  late final Set<Kink> _kinks = {..._initial.kinks};
  late final Set<Kink> _limits = {..._initial.hardLimits};

  /// Off → into → hard limit → off.
  void _cycleKink(Kink kink) => setState(() {
    if (_kinks.remove(kink)) {
      _limits.add(kink);
    } else if (!_limits.remove(kink)) {
      _kinks.add(kink);
    }
  });

  @override
  void initState() {
    super.initState();
    context.readRepo.refreshPuppyCard();
  }

  @override
  void dispose() {
    _nick.dispose();
    _age.dispose();
    _about.dispose();
    _expectations.dispose();
    _interests.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Please fill this in' : null;

  String? _validateAge(String? value) {
    final age = int.tryParse(value?.trim() ?? '');
    if (age == null) return 'Enter your age';
    if (age < minimumAge) return 'Sagitt.Velvet is for adults only';
    if (age > 99) return 'Enter your real age';
    return null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final repo = context.readRepo;
    final messenger = ScaffoldMessenger.of(context);
    await repo.updateProfile(
      repo.me.copyWith(
        nick: _nick.text.trim(),
        age: int.parse(_age.text.trim()),
        city: _city,
        gender: _gender,
        orientation: _orientation,
        availability: _availability,
        lookingFor: _lookingFor,
        role: _role,
        kinks: {..._kinks},
        hardLimits: {..._limits},
        about: _about.text.trim(),
        expectations: _expectations.text.trim(),
        interests: [
          for (final item in _interests.text.split(','))
            if (item.trim().isNotEmpty) item.trim(),
        ],
      ),
    );
    messenger.showSnackBar(const SnackBar(content: Text('Profile saved')));
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final me = repo.me;
    const gap = SizedBox(height: 16);
    return _AccountPage(
      children: [
        PageHeader(
          subtitle: 'What other people see',
          trailing: OutlinedButton(
            onPressed: () => openProfile(context, me.id),
            child: const Text('Preview'),
          ),
        ),
        const SizedBox(height: 14),
        GlassSection(
          title: 'Photos',
          children: [
            _PhotoEditor(
              label: 'The first one is your main photo.',
              photos: me.photos,
              private: false,
            ),
          ],
        ),
        GlassSection(
          title: 'Private gallery',
          order: 1,
          children: [
            _PhotoEditor(
              label: 'Shown only to people you let in.',
              photos: me.privatePhotos,
              private: true,
            ),
          ],
        ),
        GlassSection(
          title: 'Linked profile',
          order: 2,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show my sagitt.puppy card'),
              subtitle: const Text(
                'Other people here will see it on your profile.',
              ),
              value: repo.profileLinks.showPuppyCard,
              onChanged: repo.setShowPuppyCard,
            ),
            if (repo.profileLinks.showPuppyCard)
              if (repo.puppyCard case final card?)
                SagittarixProfileCardView(card: card)
              else
                Text(
                  'No card yet. Turn on sharing in sagitt.puppy, Edit profile.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Share my card with sagitt.puppy'),
              subtitle: const Text(
                'Your main photo, nick, age, city and what you are hoping for.',
              ),
              value: repo.profileLinks.shareWithPuppy,
              onChanged: repo.setShareWithPuppy,
            ),
          ],
        ),
        GlassSection(
          title: 'Details',
          order: 3,
          children: [
            Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          controller: _nick,
                          validator: _required,
                          maxLength: 24,
                          decoration: const InputDecoration(labelText: 'Nick'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _age,
                          validator: _validateAge,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Age'),
                        ),
                      ),
                    ],
                  ),
                  gap,
                  _Dropdown<String>(
                    label: 'City',
                    value: _city,
                    items: {for (final c in velvetCities.keys) c: c},
                    onChanged: (v) => setState(() => _city = v),
                  ),
                  gap,
                  _Dropdown<Gender>(
                    label: 'Gender',
                    value: _gender,
                    items: {for (final v in Gender.values) v: v.label},
                    onChanged: (v) => setState(() => _gender = v),
                  ),
                  gap,
                  _Dropdown<SexualOrientation>(
                    label: 'Orientation',
                    value: _orientation,
                    items: {
                      for (final v in SexualOrientation.values) v: v.label,
                    },
                    onChanged: (v) => setState(() => _orientation = v),
                  ),
                  gap,
                  _Dropdown<Availability>(
                    label: 'Availability',
                    value: _availability,
                    items: {for (final v in Availability.values) v: v.label},
                    onChanged: (v) => setState(() => _availability = v),
                  ),
                  const SizedBox(height: 22),
                  const SectionLabel('Looking for'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final type in ConnectionType.values)
                        FilterChip(
                          label: Text(type.label),
                          selected: _lookingFor.contains(type),
                          onSelected: (on) => setState(() {
                            _lookingFor = on
                                ? {..._lookingFor, type}
                                : ({..._lookingFor}..remove(type));
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  TextFormField(
                    controller: _expectations,
                    validator: _required,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'What you are hoping for (shown on your card)',
                    ),
                  ),
                  gap,
                  TextFormField(
                    controller: _about,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 500,
                    decoration: const InputDecoration(labelText: 'About me'),
                  ),
                  gap,
                  TextFormField(
                    controller: _interests,
                    decoration: const InputDecoration(
                      labelText: 'Interests, separated by commas',
                    ),
                  ),
                  const SizedBox(height: 22),
                  const SectionLabel('In bed'),
                  const SizedBox(height: 10),
                  _Dropdown<KinkRole?>(
                    label: 'Your role',
                    value: _role,
                    items: {
                      null: 'Rather not say',
                      for (final r in KinkRole.values) r: r.label,
                    },
                    onChanged: (v) => setState(() => _role = v),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Tap once for what you are into, twice for a hard limit '
                    '(never, with nobody), a third time to clear it. People '
                    'see both, and matching respects your limits.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final k in Kink.values)
                        FilterChip(
                          label: Text(
                            _limits.contains(k) ? 'Never: ${k.label}' : k.label,
                          ),
                          selected: _kinks.contains(k) || _limits.contains(k),
                          avatar: _limits.contains(k)
                              ? const Icon(Icons.block_rounded, size: 16)
                              : null,
                          showCheckmark: _kinks.contains(k),
                          selectedColor: _limits.contains(k)
                              ? const Color(0x66FF5470)
                              : null,
                          onSelected: (_) => _cycleKink(k),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _save,
                    child: const Text('Save profile'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Dropdown<T> extends StatelessWidget {
  const _Dropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    initialValue: value,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final entry in items.entries)
        DropdownMenuItem(value: entry.key, child: Text(entry.value)),
    ],
    onChanged: (v) {
      if (v != null) onChanged(v);
    },
  );
}

class _PhotoEditor extends StatelessWidget {
  const _PhotoEditor({
    required this.label,
    required this.photos,
    required this.private,
  });

  final String label;
  final List<VelvetPhoto> photos;
  final bool private;

  @override
  Widget build(BuildContext context) {
    final repo = context.readRepo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        SizedBox(
          height: 132,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final photo in photos)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: SizedBox(
                    width: 100,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: PhotoView(photo: photo),
                        ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: IconButton(
                            tooltip: 'Remove photo',
                            visualDensity: VisualDensity.compact,
                            iconSize: 16,
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0x80000000),
                            ),
                            icon: const Icon(Icons.close),
                            onPressed: () =>
                                repo.removeMyPhoto(photo, private: private),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              SizedBox(
                width: 100,
                child: GlassBox(
                  radius: BorderRadius.circular(16),
                  padding: EdgeInsets.zero,
                  onTap: () => repo.addMyPhoto(private: private),
                  child: const Center(
                    child: Icon(
                      Icons.add_photo_alternate_outlined,
                      color: VelvetColors.neon,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final shell = context.readShell;
    final s = repo.settings;
    final blocked = repo.blockedProfiles;
    return _AccountPage(
      children: [
        GlassSection(
          title: 'Notifications',
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('New messages'),
              value: s.messageNotifications,
              onChanged: (v) =>
                  repo.updateSettings(s.copyWith(messageNotifications: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Interest in my meetups'),
              value: s.meetupNotifications,
              onChanged: (v) =>
                  repo.updateSettings(s.copyWith(meetupNotifications: v)),
            ),
          ],
        ),
        GlassSection(
          title: 'Privacy',
          order: 1,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show when I am online'),
              value: s.showOnline,
              onChanged: (v) => repo.updateSettings(s.copyWith(showOnline: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Read receipts'),
              subtitle: const Text(
                "Off: nobody sees when you read, and you don't see theirs.",
              ),
              value: s.readReceipts,
              onChanged: (v) =>
                  repo.updateSettings(s.copyWith(readReceipts: v)),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<PhotoPermission>(
              initialValue: s.explicitFrom,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Who can send me explicit photos',
              ),
              items: [
                for (final p in PhotoPermission.values)
                  DropdownMenuItem(
                    value: p,
                    child: Text(p.label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) {
                if (v != null) {
                  repo.updateSettings(s.copyWith(explicitFrom: v));
                }
              },
            ),
          ],
        ),
        GlassSection(
          title: 'Appearance',
          order: 1,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Animations'),
              value: s.animations,
              onChanged: (v) => repo.updateSettings(s.copyWith(animations: v)),
            ),
          ],
        ),
        GlassSection(
          title: 'Blocked people',
          order: 2,
          children: [
            if (blocked.isEmpty)
              Text(
                'Nobody is blocked.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            for (final p in blocked)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ProfileAvatar(profile: p, size: 38, showStatus: false),
                title: Text(p.nick),
                trailing: TextButton(
                  onPressed: () => repo.unblock(p.id),
                  child: const Text('Unblock'),
                ),
              ),
          ],
        ),
        GlassSection(
          title: 'Account',
          order: 3,
          children: [
            OutlinedButton.icon(
              onPressed: () {
                shell.reset();
                repo.signOut();
              },
              icon: const Icon(Icons.logout, size: 17),
              label: const Text('Sign out'),
            ),
            const SizedBox(height: 12),
            Text(
              'Demo version. All people are fictional. Only saved filters are '
              'kept after the app closes.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ],
    );
  }
}
