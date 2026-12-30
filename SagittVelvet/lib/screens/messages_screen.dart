import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/format.dart';
import '../app/scope.dart';
import '../app/velvet_theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/photo_view.dart';
import 'profile_screen.dart';

/// List and thread side by side on wide screens, one at a time on phones.
class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final activeId = repo.activeConversationId;
    final active = activeId == null ? null : repo.conversation(activeId);
    final thread = active == null
        ? null
        : _Thread(key: ValueKey(active.id), conversation: active);

    if (!isWideLayout(context)) return thread ?? const _ConversationList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      child: FrostedPanel(
        radius: velvetCardRadius,
        tint: const Color(0x66120F1C),
        border: Border.all(color: SagittarixColors.glassBorder),
        child: Material(
          type: MaterialType.transparency,
          child: Row(
            children: [
              const SizedBox(width: 330, child: _ConversationList()),
              const VerticalDivider(width: 1),
              Expanded(
                child:
                    thread ??
                    const EmptyState(
                      image: VelvetArt.messages,
                      title: 'Your conversations',
                      message: 'Choose someone to pick up where you left off.',
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConversationList extends StatelessWidget {
  const _ConversationList();

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final conversations = repo.conversations;
    if (conversations.isEmpty) {
      return const EmptyState(
        image: VelvetArt.messages,
        title: 'No conversations',
        message: 'Say hello to someone who caught your eye.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: conversations.length,
      itemBuilder: (context, i) =>
          _ConversationTile(conversation: conversations[i]),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.conversation});

  final Conversation conversation;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final c = conversation;
    final peer = repo.profile(c.peerId);
    if (peer == null) return const SizedBox.shrink();
    final last = c.lastMessage;
    final selected = repo.activeConversationId == c.id;
    final unread = c.unreadCount;
    final preview = c.peerTyping
        ? 'typing…'
        : last == null
        ? ''
        : '${last.fromMe ? 'You: ' : ''}${last.text ?? 'Photo'}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        selected: selected,
        selectedTileColor: VelvetColors.violet.withValues(alpha: .22),
        selectedColor: SagittarixColors.ink,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: ProfileAvatar(profile: peer),
        title: Text(peer.nick, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          preview,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            color: c.peerTyping
                ? VelvetColors.neon
                : unread > 0
                ? SagittarixColors.ink
                : SagittarixColors.muted,
          ),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (last != null)
              Text(
                formatClock(last.sentAt),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (unread > 0) ...[
              const SizedBox(height: 4),
              Badge(label: Text('$unread')),
            ],
          ],
        ),
        onTap: () => repo.setActiveConversation(c.id),
      ),
    );
  }
}

class _Thread extends StatefulWidget {
  const _Thread({super.key, required this.conversation});

  final Conversation conversation;

  @override
  State<_Thread> createState() => _ThreadState();
}

class _ThreadState extends State<_Thread> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    context.readRepo.sendText(widget.conversation.id, body);
    _text.clear();
    _focus.requestFocus();
  }

  Future<void> _delete(Profile peer) async {
    final repo = context.readRepo;
    final confirmed = await confirmAction(
      context,
      title: 'Delete this conversation?',
      message: 'All messages with ${peer.nick} will be removed.',
      action: 'Delete',
    );
    if (confirmed) await repo.deleteConversation(widget.conversation.id);
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final c = widget.conversation;
    final peer = repo.profile(c.peerId);
    if (peer == null) return const SizedBox.shrink();
    final messages = c.messages;
    final typingOffset = c.peerTyping ? 1 : 0;

    return Column(
      children: [
        _ThreadHeader(
          peer: peer,
          typing: c.peerTyping,
          onDelete: () => _delete(peer),
        ),
        const Divider(height: 1),
        Expanded(
          child: messages.isEmpty && !c.peerTyping
              ? EmptyState(
                  image: VelvetArt.messages,
                  title: 'Start with ${peer.nick}',
                  message: peer.expectations,
                )
              : ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  itemCount: messages.length + typingOffset,
                  itemBuilder: (context, i) {
                    if (c.peerTyping && i == 0) return const _TypingBubble();
                    final index = messages.length - 1 - (i - typingOffset);
                    final message = messages[index];
                    final isNewest = index == messages.length - 1;
                    return _Bubble(
                      key: ValueKey(message.id),
                      message: message,
                      showStatus: message.fromMe && isNewest,
                      onReveal: () => repo.revealPhoto(c.id, message.id),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                PopupMenuButton<bool>(
                  tooltip: 'Send a photo',
                  icon: const Icon(Icons.image_outlined),
                  onSelected: (explicit) =>
                      repo.sendPhoto(c.id, explicit: explicit),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: false, child: Text('Send a photo')),
                    PopupMenuItem(
                      value: true,
                      child: Text(
                        'Send an explicit photo (blurred until they look)',
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: TextField(
                    controller: _text,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: 'Write a message',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Send',
                  icon: const Icon(Icons.send_rounded, size: 18),
                  onPressed: _send,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ThreadHeader extends StatelessWidget {
  const _ThreadHeader({
    required this.peer,
    required this.typing,
    required this.onDelete,
  });

  final Profile peer;
  final bool typing;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final repo = context.readRepo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
      child: Row(
        children: [
          if (!isWideLayout(context))
            IconButton(
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => repo.setActiveConversation(null),
            )
          else
            const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => openProfile(context, peer.id),
              child: Row(
                children: [
                  ProfileAvatar(profile: peer, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          peer.nick,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          typing ? 'typing…' : presenceLabel(peer),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: typing ? VelvetColors.neon : null,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          PopupMenuButton<void>(
            tooltip: 'Conversation options',
            itemBuilder: (_) => [
              PopupMenuItem(
                onTap: () => openProfile(context, peer.id),
                child: const Text('View profile'),
              ),
              PopupMenuItem(
                onTap: onDelete,
                child: const Text('Delete conversation'),
              ),
              PopupMenuItem(
                onTap: () => confirmBlock(context, peer),
                child: Text('Block ${peer.nick}'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    super.key,
    required this.message,
    required this.showStatus,
    required this.onReveal,
  });

  final ChatMessage message;

  /// Shows an explicit photo the user received.
  final VoidCallback onReveal;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromMe;
    const corner = Radius.circular(20);
    const tail = Radius.circular(6);
    final photo = message.photo;
    final maxWidth = MediaQuery.sizeOf(context).width * .72;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth.clamp(0, 460).toDouble(),
            ),
            child: Container(
              clipBehavior: Clip.antiAlias,
              padding: photo == null
                  ? const EdgeInsets.symmetric(horizontal: 15, vertical: 10)
                  : EdgeInsets.zero,
              decoration: BoxDecoration(
                gradient: mine
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [VelvetColors.bubble, VelvetColors.violetDeep],
                      )
                    : null,
                color: mine ? null : SagittarixColors.glass,
                border: mine
                    ? null
                    : Border.all(color: SagittarixColors.glassBorder),
                boxShadow: mine
                    ? accentGlow(VelvetColors.violet, .28, 16)
                    : null,
                borderRadius: BorderRadius.only(
                  topLeft: corner,
                  topRight: corner,
                  bottomLeft: mine ? corner : tail,
                  bottomRight: mine ? tail : corner,
                ),
              ),
              child: photo == null
                  ? Text(message.text ?? '')
                  : message.explicit && !mine && !message.revealed
                  ? GestureDetector(
                      onTap: onReveal,
                      child: SizedBox(
                        width: 220,
                        height: 280,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            PhotoView(photo: photo, blurred: true),
                            const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.visibility_outlined),
                                  SizedBox(height: 6),
                                  Text(
                                    'Explicit · tap to look',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : GestureDetector(
                      onTap: () => showPhotoViewer(context, photo),
                      child: SizedBox(
                        width: 220,
                        height: 280,
                        child: PhotoView(photo: photo),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatClock(message.sentAt),
                style: const TextStyle(
                  fontSize: 10.5,
                  color: SagittarixColors.muted,
                ),
              ),
              if (mine) ...[
                const SizedBox(width: 4),
                _Receipt(status: message.status),
              ],
              if (showStatus) ...[
                const SizedBox(width: 4),
                Text(
                  switch (message.status) {
                    MessageStatus.sent => 'Sent',
                    MessageStatus.delivered => 'Delivered',
                    MessageStatus.read => 'Read',
                  },
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: SagittarixColors.muted,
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

class _Receipt extends StatelessWidget {
  const _Receipt({required this.status});

  final MessageStatus status;

  @override
  Widget build(BuildContext context) => Icon(
    status == MessageStatus.sent ? Icons.done : Icons.done_all,
    size: 13,
    color: status == MessageStatus.read
        ? VelvetColors.neon
        : SagittarixColors.muted,
  );
}

class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    if (sagittarixMotion) _clock.repeat();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: SagittarixColors.glass,
        border: Border.all(color: SagittarixColors.glassBorder),
        borderRadius: BorderRadius.circular(18),
      ),
      child: AnimatedBuilder(
        animation: _clock,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: VelvetColors.neon.withValues(
                    alpha: ((_clock.value * 3 - i) % 3) < 1 ? .95 : .3,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
