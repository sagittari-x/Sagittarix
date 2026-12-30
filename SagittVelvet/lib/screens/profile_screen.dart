import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/format.dart';
import '../app/scope.dart';
import '../app/velvet_theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/photo_view.dart';

void openProfile(BuildContext context, String profileId) {
  Navigator.of(context)
      .push(sagittarixFadeRoute<void>(ProfileScreen(profileId: profileId)));
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.profileId});

  final String profileId;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int _photo = 0;

  Future<void> _message() async {
    final shell = context.readShell;
    final navigator = Navigator.of(context);
    await shell.openChat(widget.profileId);
    navigator.popUntil((route) => route.isFirst);
  }

  Future<void> _report(Profile p) async {
    final repo = context.readRepo;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final result = await showDialog<(ReportReason, String, bool)>(
      context: context,
      builder: (_) => _ReportDialog(nick: p.nick),
    );
    if (result == null) return;
    final (reason, details, alsoBlock) = result;
    await repo.report(p.id, reason, details);
    if (alsoBlock) await repo.block(p.id);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          reason.urgent
              ? 'Reported. This goes to the top of the queue.'
              : 'Reported. Thank you.',
        ),
      ),
    );
    if (alsoBlock) navigator.pop();
  }

  Future<void> _block(Profile p) async {
    final navigator = Navigator.of(context);
    if (await confirmBlock(context, p)) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final p = repo.profile(widget.profileId);
    if (p == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          image: VelvetArt.quiet,
          title: 'Profile unavailable',
          message: 'This person can no longer be seen.',
        ),
      );
    }
    final own = p.id == repo.me.id;
    final wide = MediaQuery.sizeOf(context).width >= velvetWideLayout;
    final index = p.photos.isEmpty ? 0 : _photo.clamp(0, p.photos.length - 1);
    final photo = p.photos.isEmpty ? null : p.photos[index];

    final media = _PhotoPanel(
      profile: p,
      photo: photo,
      selected: index,
      onSelect: (i) => setState(() => _photo = i),
    );
    final details = _Details(
      profile: p,
      own: own,
      onMessage: _message,
      onBlock: () => _block(p),
    );

    return Scaffold(
      backgroundColor: SagittarixColors.bg,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: own ? const Text('How others see you') : null,
        actions: [
          if (!own)
            PopupMenuButton<void>(
              tooltip: 'More',
              itemBuilder: (_) => [
                PopupMenuItem(
                  onTap: () => _report(p),
                  child: Text('Report ${p.nick}'),
                ),
                PopupMenuItem(
                  onTap: () => _block(p),
                  child: Text('Block ${p.nick}'),
                ),
              ],
            ),
          if (sagittarixDesktop) ...[
            const WindowControls(),
            const SizedBox(width: 12),
          ],
        ],
      ),
      body: SagittarixBackdrop(
        overContent: true,
        child: wide
            ? SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 56, 28, 20),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: media),
                          const SizedBox(width: 28),
                          Expanded(
                            flex: 6,
                            child: SingleChildScrollView(child: details),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            : ListView(
                padding: EdgeInsets.zero,
                children: [
                  SizedBox(
                    height: MediaQuery.sizeOf(context).height * .68,
                    child: media,
                  ),
                  Padding(padding: const EdgeInsets.all(20), child: details),
                ],
              ),
      ),
    );
  }
}

class _PhotoPanel extends StatelessWidget {
  const _PhotoPanel({
    required this.profile,
    required this.photo,
    required this.selected,
    required this.onSelect,
  });

  final Profile profile;
  final VelvetPhoto? photo;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final current = photo;
    return Column(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: current == null
                ? null
                : () => showPhotoViewer(context, current),
            child: ClipRRect(
              borderRadius: velvetCardRadius,
              child: AnimatedSwitcher(
                duration: sxMs(320),
                child: SizedBox.expand(
                  key: ValueKey(selected),
                  child: PhotoView(photo: current),
                ),
              ),
            ),
          ),
        ),
        if (profile.photos.length > 1) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 68,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              itemCount: profile.photos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) => _Thumb(
                photo: profile.photos[i],
                selected: i == selected,
                onTap: () => onSelect(i),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.photo,
    required this.selected,
    required this.onTap,
  });

  final VelvetPhoto photo;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: AnimatedContainer(
      duration: sxMs(180),
      width: 56,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? VelvetColors.neon : Colors.transparent,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: PhotoView(photo: photo),
      ),
    ),
  );
}

class _Details extends StatelessWidget {
  const _Details({
    required this.profile,
    required this.own,
    required this.onMessage,
    required this.onBlock,
  });

  final Profile profile;
  final bool own;
  final VoidCallback onMessage;
  final VoidCallback onBlock;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final p = profile;
    final theme = Theme.of(context).textTheme;
    final favorite = repo.isFavorite(p.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: NeonTitle(
                '${p.nick}, ${p.age}',
                style: theme.headlineMedium?.copyWith(fontSize: 32),
              ),
            ),
            if (p.verified) ...[
              const SizedBox(width: 10),
              const Tooltip(
                message: 'Verified',
                child: Icon(Icons.verified_outlined, color: VelvetColors.neon),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            StatusDot(online: p.online),
            Text(presenceLabel(p), style: theme.bodySmall),
            Text(
              own
                  ? '· ${p.city}'
                  : '· ${p.city}, ${formatDistance(repo.distanceKm(p))}',
              style: theme.bodySmall,
            ),
          ],
        ),
        if (!own) ...[
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: NeonPulse(
                  intensity: .5,
                  child: FilledButton.icon(
                    onPressed: onMessage,
                    icon: const Icon(Icons.send_rounded, size: 17),
                    label: const Text('Send a message'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              IconButton.outlined(
                tooltip: favorite
                    ? 'Remove from favorites'
                    : 'Add to favorites',
                color: favorite ? VelvetColors.neon : null,
                icon: Icon(favorite ? Icons.favorite : Icons.favorite_border),
                onPressed: () => repo.toggleFavorite(p.id),
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        _Block(
          label: 'About me',
          child: Text(p.about, style: theme.bodyLarge?.copyWith(height: 1.6)),
        ),
        _Block(
          label: 'Looking for',
          child: _Tags([for (final t in p.lookingFor) t.label]),
        ),
        _Block(
          label: 'Availability',
          child: VelvetTag(p.availability.label, icon: Icons.schedule_outlined),
        ),
        _Block(
          label: 'Preferences',
          child: _Tags([p.gender.label, p.orientation.label, ...p.preferences]),
        ),
        _Block(label: 'Interests', child: _Tags(p.interests)),
        if (p.role != null || p.kinks.isNotEmpty || p.hardLimits.isNotEmpty)
          _Block(
            label: 'In bed',
            child: _KinkBlock(profile: p, me: own ? null : repo.me),
          ),
        if (repo.linkedCard(p) case final card?)
          _Block(
            label: card.appName,
            child: SagittarixProfileCardView(card: card),
          ),
        if (p.privatePhotos.isNotEmpty)
          _Block(
            label: 'Private gallery',
            child: _PrivateGallery(profile: p, own: own),
          ),
      ],
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      GlassSection(title: label, children: [child]);
}

/// Role, what they are into (shared kinks marked) and their hard limits,
/// with how well they fit the viewer.
class _KinkBlock extends StatelessWidget {
  const _KinkBlock({required this.profile, this.me});

  final Profile profile;

  /// The viewer; null on one's own profile.
  final Profile? me;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final viewer = me;
    final match = viewer == null ? null : kinkMatch(viewer, p);
    final clashes = viewer == null ? const <Kink>{} : kinkClashes(viewer, p);
    final shared = viewer == null
        ? const <Kink>{}
        : viewer.kinks.intersection(p.kinks);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (p.role != null)
              VelvetTag(p.role!.label, icon: Icons.swap_vert_rounded),
            if (match != null)
              VelvetTag('$match% match', icon: Icons.local_fire_department),
          ],
        ),
        if (clashes.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Clash: ${clashes.map((k) => k.label).join(', ')} is a hard '
            'limit for one of you. Talk before you touch.',
            style: const TextStyle(color: Color(0xFFFF8FA0)),
          ),
        ],
        if (p.kinks.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('Into', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in p.kinks)
                VelvetTag(
                  k.label,
                  icon: shared.contains(k) ? Icons.favorite : null,
                ),
            ],
          ),
        ],
        if (p.hardLimits.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            'Hard limits',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in p.hardLimits)
                VelvetTag(k.label, icon: Icons.block_rounded),
            ],
          ),
        ],
      ],
    );
  }
}

class _Tags extends StatelessWidget {
  const _Tags(this.labels);

  final List<String> labels;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [for (final label in labels) VelvetTag(label)],
  );
}

class _PrivateGallery extends StatelessWidget {
  const _PrivateGallery({required this.profile, required this.own});

  final Profile profile;
  final bool own;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final access = own ? GalleryAccess.granted : repo.galleryAccess(profile.id);
    final unlocked = access == GalleryAccess.granted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          children: [
            for (final photo in profile.privatePhotos)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: GestureDetector(
                  onTap: unlocked
                      ? () => showPhotoViewer(context, photo)
                      : null,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PhotoView(photo: photo, blurred: !unlocked),
                      if (!unlocked)
                        const Center(child: Icon(Icons.lock_outline, size: 20)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (!unlocked) ...[
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: access == GalleryAccess.locked
                ? () => repo.requestGallery(profile.id)
                : null,
            icon: Icon(
              access == GalleryAccess.locked
                  ? Icons.key_outlined
                  : Icons.hourglass_top_outlined,
              size: 17,
            ),
            label: Text(
              access == GalleryAccess.locked
                  ? 'Request access'
                  : 'Request sent',
            ),
          ),
        ],
      ],
    );
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.nick});

  final String nick;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  ReportReason? _reason;
  bool _block = true;
  final _details = TextEditingController();

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Report ${widget.nick}'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('What is wrong?'),
            const SizedBox(height: 6),
            RadioGroup<ReportReason>(
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v),
              child: Column(
                children: [
                  for (final r in ReportReason.values)
                    RadioListTile<ReportReason>(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: r,
                      title: Text(r.label),
                    ),
                ],
              ),
            ),
            TextField(
              controller: _details,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Anything the moderators should know (optional)',
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _block,
              onChanged: (v) => setState(() => _block = v ?? true),
              title: Text('Also block ${widget.nick}'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _reason == null
            ? null
            : () => Navigator.pop(context, (
                _reason!,
                _details.text,
                _block,
              )),
        child: const Text('Send report'),
      ),
    ],
  );
}

