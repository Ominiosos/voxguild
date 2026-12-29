import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/config.dart';
import '../core/preferences.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../state/app_controller.dart';
import 'badrolls_features.dart';
import 'common_widgets.dart';
import 'emoji_gif_studio.dart';
import 'friends_view.dart';
import 'ominiosos_branding.dart';
import 'user_settings_dialog.dart';

class ChatView extends StatefulWidget {
  const ChatView({
    super.key,
    required this.controller,
    required this.title,
    this.subtitle,
    this.isDm = false,
    this.forVoiceSideChat = false,
    this.onCloseSideChat,
  });

  final AppController controller;
  final String title;
  final String? subtitle;
  final bool isDm;
  final bool forVoiceSideChat;
  final VoidCallback? onCloseSideChat;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final Set<String> _revealedImageMessageIds = <String>{};
  Uint8List? _pendingBytes;
  String? _pendingName;
  bool _sending = false;
  String? _hoveredMessageId;
  String? _mentionQuery;

  @override
  void dispose() {
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  bool get _pendingIsImage {
    final n = (_pendingName ?? '').toLowerCase();
    return n.endsWith('.png') ||
        n.endsWith('.jpg') ||
        n.endsWith('.jpeg') ||
        n.endsWith('.gif') ||
        n.endsWith('.webp');
  }

  void _updateMentionQuery(String text) {
    final sel = _msgCtrl.selection;
    final caret = sel.isValid ? sel.baseOffset : text.length;
    final before = text.substring(0, caret.clamp(0, text.length));
    final match = RegExp(r'(?:^|\s)@([a-zA-Z0-9_.\-]{0,24})$').firstMatch(before);
    final nextQuery = match?.group(1);
    if (nextQuery != _mentionQuery) {
      setState(() => _mentionQuery = nextQuery);
    }
  }

  void _insertMention(String handle) {
    final text = _msgCtrl.text;
    final sel = _msgCtrl.selection;
    final caret = sel.isValid ? sel.baseOffset : text.length;
    final before = text.substring(0, caret.clamp(0, text.length));
    final after = text.substring(caret.clamp(0, text.length));
    final replacedBefore = before.replaceFirst(
      RegExp(r'@([a-zA-Z0-9_.\-]{0,24})$'),
      '@$handle ',
    );
    _msgCtrl.text = '$replacedBefore$after';
    _msgCtrl.selection = TextSelection.collapsed(offset: replacedBefore.length);
    setState(() => _mentionQuery = null);
  }

  Future<void> _pickAttachment() async {
    try {
      final picked = await pickAnyBadRollsAttachment();
      if (picked == null) return;
      setState(() {
        _pendingBytes = picked.bytes;
        _pendingName = picked.filename;
      });
    } catch (_) {}
  }

  void _beginInlineEdit(ChatMessage msg) {
    widget.controller.setEditingTarget(msg);
    _msgCtrl.text = msg.content;
    _msgCtrl.selection = TextSelection.collapsed(offset: _msgCtrl.text.length);
    setState(() {});
  }

  Future<void> _send() async {
    if (_sending) return;
    final text = _msgCtrl.text;
    final bytes = _pendingBytes;
    final name = _pendingName;
    if (text.trim().isEmpty && bytes == null) return;

    setState(() {
      _sending = true;
      _mentionQuery = null;
    });
    try {
      if (widget.forVoiceSideChat) {
        final editing = widget.controller.editingMessage;
        if (editing != null && bytes == null) {
          widget.controller.setEditingTarget(null);
          await widget.controller.editMessageContent(editing.id, text, inVoiceChat: true);
        } else {
          await widget.controller.sendVoiceChatMessage(
            text,
            imageBytes: bytes,
            imageName: name,
          );
        }
      } else {
        await widget.controller.sendMessage(text, imageBytes: bytes, imageName: name);
      }
      _msgCtrl.clear();
      setState(() {
        _pendingBytes = null;
        _pendingName = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent + 140,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutQuart,
          );
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Falha no despacho: $e'), backgroundColor: VoxColors.crimson),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _openAuthorProfile(BuildContext context, ChatMessage msg) {
    final c = widget.controller;
    final isMe = msg.authorId == c.currentUser?.id;

    if (isMe && c.currentUser != null) {
      final me = c.currentUser!;
      final myMem = c.myMembership;
      showUserProfileDialog(
        context,
        displayName: msg.authorName,
        globalDisplayName: me.displayName,
        handle: me.handle,
        avatarColor: me.avatarColor,
        photoUrl: myMem?.serverAvatarUrl ?? me.photoUrl,
        bannerColor: me.bannerColor,
        bannerUrl: myMem?.serverBannerUrl ?? me.bannerUrl,
        bannerStyle: me.bannerStyle,
        profileFlag: me.profileFlag,
        avatarFrame: me.avatarFrame,
        pronouns: me.pronouns,
        bio: me.bio,
        status: me.status,
        statusEmoji: me.statusEmoji,
        customStatus: me.customStatus,
        roleName: myMem?.roleName,
        roleColor: myMem?.roleColor,
        createdAt: me.createdAt,
        trailingAction: ElevatedButton.icon(
          onPressed: () {
            Navigator.pop(context);
            showUserSettingsDialog(context, c);
          },
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: const Text('Personalizar Minha Ficha'),
        ),
      );
      return;
    }

    ServerMember? member;
    for (final m in c.members) {
      if (m.userId == msg.authorId) {
        member = m;
        break;
      }
    }

    if (member != null) {
      showUserProfileDialog(
        context,
        displayName: member.displayName,
        globalDisplayName: member.globalDisplayName,
        handle: member.handle,
        avatarColor: member.avatarColor,
        photoUrl: member.photoUrl,
        bannerColor: member.bannerColor,
        bannerUrl: member.bannerUrl,
        bannerStyle: member.bannerStyle,
        profileFlag: member.profileFlag,
        avatarFrame: member.avatarFrame,
        pronouns: member.pronouns,
        bio: member.bio,
        status: member.status,
        statusEmoji: member.statusEmoji,
        customStatus: member.customStatus,
        roleName: member.roleName,
        roleColor: member.roleColor,
        createdAt: member.joinedAt,
        trailingAction: buildProfileFriendshipActions(
          context,
          c,
          member.userId,
          member.handle,
        ),
      );
      return;
    }

    if (widget.isDm && c.selectedDm?.peer.id == msg.authorId) {
      final peer = c.selectedDm!.peer;
      showUserProfileDialog(
        context,
        displayName: peer.displayName,
        handle: peer.handle,
        avatarColor: peer.avatarColor,
        photoUrl: peer.photoUrl,
        bannerColor: peer.bannerColor,
        bannerUrl: peer.bannerUrl,
        bannerStyle: peer.bannerStyle,
        profileFlag: peer.profileFlag,
        avatarFrame: peer.avatarFrame,
        pronouns: peer.pronouns,
        bio: peer.bio,
        status: peer.status,
        statusEmoji: peer.statusEmoji,
        customStatus: peer.customStatus,
        createdAt: peer.createdAt,
        trailingAction: buildProfileFriendshipActions(context, c, peer.id, peer.handle),
      );
      return;
    }

    showUserProfileDialog(
      context,
      displayName: msg.authorName,
      handle: msg.authorHandle.isNotEmpty ? msg.authorHandle : 'iniciado',
      avatarColor: msg.authorAvatarColor,
      photoUrl: msg.authorPhotoUrl,
      avatarFrame: msg.authorAvatarFrame,
      roleName: msg.authorRoleName,
      roleColor: msg.authorRoleColor,
      trailingAction: buildProfileFriendshipActions(
        context,
        c,
        msg.authorId,
        msg.authorHandle,
      ),
    );
  }

  Widget _buildImageWidget(ChatMessage msg, UserPreferences prefs) {
    final showImg = prefs.showImagePreviews || _revealedImageMessageIds.contains(msg.id);
    if (!showImg) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _revealedImageMessageIds.add(msg.id)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: VoxColors.graphiteSidebar,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: VoxColors.graphiteBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.visibility_outlined, size: 17, color: VoxColors.blurple),
                const SizedBox(width: 8),
                const Text(
                  'Mídia selada pelas suas preferências: clique para inspecionar',
                  style: TextStyle(fontSize: 12, color: VoxColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360, maxHeight: 280),
          child: Image.network(
            VoxConfig.resolveMediaUrl(msg.imageUrl),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              padding: const EdgeInsets.all(16),
              color: VoxColors.graphiteElevated,
              child: const Text(
                'Evidência visual indisponível',
                style: TextStyle(color: VoxColors.textMuted),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final prefs = c.userPrefs;
    final myId = c.currentUser?.id;
    final myHandle = c.currentUser?.handle;
    final canMod = !widget.isDm &&
        ((c.myMembership?.canModerateMessages ?? false) ||
            (c.myMembership?.canManageChannels ?? false) ||
            c.selectedServer?.ownerId == myId);
    final timeFmt = DateFormat(prefs.use24HourTime ? 'HH:mm' : 'h:mm a');
    final isCompactMode = prefs.chatDensity == ChatDensity.compact;
    final msgFontSize = 14.0 * prefs.chatFontScale;
    final activeMessages = widget.forVoiceSideChat ? c.voiceChatMessages : c.messages;
    final activeReply = widget.forVoiceSideChat ? c.voiceChatReplyingTo : c.replyingTo;
    final activeEdit = c.editingMessage;
    final activeTyping = widget.forVoiceSideChat ? c.voiceChatTypingLabel : c.typingLabel;
    final showThreadDrawer = !widget.forVoiceSideChat &&
        !widget.isDm &&
        c.activeThreadParent != null &&
        MediaQuery.of(context).size.width >= 760;

    final mentionCandidates = _mentionQuery == null
        ? const <({String handle, String name})>[]
        : [
            if (widget.isDm && c.selectedDm != null)
              (handle: c.selectedDm!.peer.handle, name: c.selectedDm!.peer.displayName)
            else
              ...c.members.map((m) => (handle: m.handle, name: m.displayName)),
          ]
            .where((m) =>
                m.handle.isNotEmpty &&
                (m.handle.toLowerCase().contains(_mentionQuery!.toLowerCase()) ||
                    m.name.toLowerCase().contains(_mentionQuery!.toLowerCase())))
            .take(5)
            .toList();

    final chatColumn = Column(
      children: [
        // Channel / DM header
        Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: VoxColors.graphiteChat,
            border: Border(bottom: BorderSide(color: VoxColors.graphiteBorder)),
          ),
          child: Row(
            children: [
              Icon(
                widget.forVoiceSideChat
                    ? Icons.forum_rounded
                    : (widget.isDm ? Icons.alternate_email_rounded : Icons.tag_rounded),
                color: VoxColors.ominiososGold,
                size: 20,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  widget.forVoiceSideChat ? 'Chat • ${widget.title}' : widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (!widget.forVoiceSideChat &&
                  widget.subtitle != null &&
                  widget.subtitle!.isNotEmpty) ...[
                const SizedBox(width: 12),
                Container(width: 1, height: 18, color: VoxColors.graphiteBorder),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: VoxColors.textMuted, fontSize: 12),
                  ),
                ),
              ] else
                const Spacer(),

              // 1-on-1 DM Direct Voice/Video Call Button!
              if (widget.isDm && !widget.forVoiceSideChat && c.selectedDm != null)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      backgroundColor: VoxColors.ominiososGold,
                      foregroundColor: VoxColors.ominiososBlack,
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    ),
                    onPressed: () => c.startDmVoiceCall(c.selectedDm!),
                    icon: const Icon(Icons.phone_in_talk_rounded,
                        size: 15, color: VoxColors.ominiososBlack),
                    label: const Text(
                      'Chamar por Voz',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),

              IconButton(
                tooltip: 'Rolar Dados BadRolls',
                visualDensity: VisualDensity.compact,
                onPressed: () => showBadRollsDiceTrayDialog(
                  context,
                  c,
                  forVoiceSideChat: widget.forVoiceSideChat,
                ),
                icon: const Icon(Icons.casino_outlined,
                    size: 19, color: VoxColors.ominiososGold),
              ),
              IconButton(
                tooltip: 'Mensagens Fixadas',
                visualDensity: VisualDensity.compact,
                onPressed: () => showPinnedMessagesDialog(
                  context,
                  c,
                  forVoiceSideChat: widget.forVoiceSideChat,
                ),
                icon: const Icon(Icons.push_pin_outlined,
                    size: 18, color: VoxColors.textSecondary),
              ),
              if (!widget.isDm && !widget.forVoiceSideChat && c.selectedServer != null)
                IconButton(
                  tooltip: 'Buscar em todo o Santuário',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => showServerSearchDialog(context, c),
                  icon: const Icon(Icons.search_rounded,
                      size: 19, color: VoxColors.textSecondary),
                ),
              if (widget.onCloseSideChat != null)
                IconButton(
                  tooltip: 'Fechar chat da chamada',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onCloseSideChat,
                  icon: const Icon(Icons.close_rounded, size: 19, color: VoxColors.textSecondary),
                ),
            ],
          ),
        ),

        // Messages list
        Expanded(
          child: activeMessages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          'assets/images/badrolls_logo.png',
                          width: 144,
                          height: 144,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          widget.forVoiceSideChat
                              ? 'Transcrição da Call: ${widget.title}'
                              : (widget.isDm
                                  ? 'Canal confidencial com ${widget.title}'
                                  : 'Câmara #${widget.title} aberta'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.forVoiceSideChat
                              ? 'Mande links, fichas PDF ou role dados (/roll 1d20, /vtm 6 2) durante a chamada.'
                              : 'Quebre o silêncio ritual: envie uma mensagem, crie uma enquete ou digite /roll 1d20.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: VoxColors.textMuted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  itemCount: activeMessages.length,
                  itemBuilder: (context, idx) {
                    final msg = activeMessages[idx];
                    final isHovered = _hoveredMessageId == msg.id;
                    final timeStr =
                        msg.createdAt != null ? timeFmt.format(msg.createdAt!.toLocal()) : '';
                    final isAuthor = msg.authorId == myId;
                    final canDelete = isAuthor || canMod;
                    final canPin = widget.isDm || isAuthor || canMod;
                    final authorColor = msg.authorRoleColor != null
                        ? VoxColors.fromHex(msg.authorRoleColor)
                        : VoxColors.textPrimary;

                    return MouseRegion(
                      onEnter: (_) => setState(() => _hoveredMessageId = msg.id),
                      onExit: (_) => setState(() => _hoveredMessageId = null),
                      child: Container(
                        color: msg.pinned
                            ? VoxColors.ominiososGold.withValues(alpha: 0.045)
                            : (isHovered
                                ? VoxColors.graphiteDeepest.withValues(alpha: 0.45)
                                : Colors.transparent),
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: isCompactMode ? 4 : 6.5,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!isCompactMode) ...[
                              InkWell(
                                borderRadius: BorderRadius.circular(99),
                                onTap: () => _openAuthorProfile(context, msg),
                                child: AvatarWithStatus(
                                  name: msg.authorName,
                                  colorHex: msg.authorAvatarColor,
                                  photoUrl: msg.authorPhotoUrl,
                                  avatarFrame: msg.authorAvatarFrame,
                                  size: 40,
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (msg.pinned)
                                    const Padding(
                                      padding: EdgeInsets.only(bottom: 3),
                                      child: Row(
                                        children: [
                                          Icon(Icons.push_pin_rounded,
                                              size: 11, color: VoxColors.ominiososGold),
                                          SizedBox(width: 4),
                                          Text(
                                            'FIXADA NOS ARQUIVOS',
                                            style: TextStyle(
                                              fontFamily: 'JetBrainsMono',
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                              color: VoxColors.ominiososGold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (msg.replyToPreview != null)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.subdirectory_arrow_right_rounded,
                                              size: 14, color: VoxColors.textMuted),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${msg.replyToAuthorName ?? 'Iniciado'}: ',
                                            style: TextStyle(
                                              color: VoxColors.blurple,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Expanded(
                                            child: Text(
                                              msg.replyToPreview!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  color: VoxColors.textMuted, fontSize: 11),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (isCompactMode)
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.baseline,
                                      textBaseline: TextBaseline.alphabetic,
                                      children: [
                                        Text(
                                          timeStr,
                                          style: const TextStyle(
                                            color: VoxColors.textMuted,
                                            fontSize: 11,
                                            fontFamily: 'JetBrainsMono',
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        InkWell(
                                          onTap: () => _openAuthorProfile(context, msg),
                                          child: Text(
                                            '${msg.authorName}:',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: msgFontSize,
                                              color: authorColor,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: BadRollsMarkdownText(
                                            text: msg.content,
                                            fontSize: msgFontSize,
                                            myHandle: myHandle,
                                          ),
                                        ),
                                      ],
                                    )
                                  else ...[
                                    Row(
                                      children: [
                                        InkWell(
                                          onTap: () => _openAuthorProfile(context, msg),
                                          child: Text(
                                            msg.authorName,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                              color: authorColor,
                                            ),
                                          ),
                                        ),
                                        if (msg.authorRoleName != null) ...[
                                          const SizedBox(width: 6),
                                          RoleBadge(
                                            name: msg.authorRoleName!,
                                            colorHex: msg.authorRoleColor ?? '#B8C3D9',
                                          ),
                                        ],
                                        const SizedBox(width: 8),
                                        Text(
                                          timeStr,
                                          style: const TextStyle(
                                            color: VoxColors.textMuted,
                                            fontSize: 11,
                                            fontFamily: 'JetBrainsMono',
                                          ),
                                        ),
                                        if (msg.edited) ...[
                                          const SizedBox(width: 5),
                                          const Text(
                                            '(editado)',
                                            style: TextStyle(
                                              color: VoxColors.textMuted,
                                              fontSize: 10.5,
                                              fontStyle: FontStyle.italic,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (msg.content.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      BadRollsMarkdownText(
                                        text: msg.content,
                                        fontSize: msgFontSize,
                                        myHandle: myHandle,
                                      ),
                                    ],
                                  ],

                                  if (msg.rollData != null)
                                    DiceRollMessageCard(roll: msg.rollData!),

                                  if (msg.pollData != null)
                                    PollMessageCard(
                                      poll: msg.pollData!,
                                      currentUserId: myId,
                                      onVote: (optId) => c.voteOnPoll(
                                        msg.id,
                                        optId,
                                        inVoiceChat: widget.forVoiceSideChat,
                                      ),
                                    ),

                                  if (msg.imageUrl != null && msg.imageUrl!.isNotEmpty)
                                    _buildImageWidget(msg, prefs),

                                  if (msg.attachmentUrl != null && msg.attachmentUrl!.isNotEmpty)
                                    FileAttachmentCard(
                                      attachmentUrl: msg.attachmentUrl!,
                                      attachmentName: msg.attachmentName ?? 'anexo',
                                    ),

                                  if (!widget.isDm &&
                                      !widget.forVoiceSideChat &&
                                      msg.threadReplyCount > 0) ...[
                                    const SizedBox(height: 6),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(6),
                                      onTap: () => c.openThread(msg),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 9, vertical: 4.5),
                                        decoration: BoxDecoration(
                                          color: VoxColors.graphiteSidebar,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                              color: VoxColors.ominiososGold.withValues(alpha: 0.4)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.account_tree_outlined,
                                                size: 13, color: VoxColors.ominiososGold),
                                            const SizedBox(width: 6),
                                            Text(
                                              '${msg.threadTitle != null && msg.threadTitle!.isNotEmpty ? '${msg.threadTitle!} • ' : ''}${msg.threadReplyCount} resposta${msg.threadReplyCount == 1 ? '' : 's'} no tópico',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: VoxColors.ominiososGold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],

                                  if (msg.reactions.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: msg.reactions.entries.map((entry) {
                                        final reacted = myId != null && entry.value.contains(myId);
                                        return ReactionChipWidget(
                                          reactionKey: entry.key,
                                          count: entry.value.length,
                                          reacted: reacted,
                                          onTap: () => widget.forVoiceSideChat
                                              ? c.toggleVoiceChatReaction(msg.id, entry.key)
                                              : c.toggleReaction(msg.id, entry.key),
                                        );
                                      }).toList(),
                                    ),
                                  ],

                                  if (isHovered)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Wrap(
                                        spacing: 2,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          QuickReactionBar(
                                            customEmojis: c.customEmojis,
                                            onReact: (emoji) => widget.forVoiceSideChat
                                                ? c.toggleVoiceChatReaction(msg.id, emoji)
                                                : c.toggleReaction(msg.id, emoji),
                                            onOpenMorePicker: () => showEmojiAndGifPickerDialog(
                                              context,
                                              c,
                                              onPickReaction: (token) => widget.forVoiceSideChat
                                                  ? c.toggleVoiceChatReaction(msg.id, token)
                                                  : c.toggleReaction(msg.id, token),
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Responder',
                                            visualDensity: VisualDensity.compact,
                                            icon: const Icon(Icons.reply_rounded,
                                                size: 16, color: VoxColors.textSecondary),
                                            onPressed: () => widget.forVoiceSideChat
                                                ? c.setVoiceChatReplyTarget(msg)
                                                : c.setReplyTarget(msg),
                                          ),
                                          if (!widget.isDm && !widget.forVoiceSideChat)
                                            IconButton(
                                              tooltip: 'Abrir Tópico',
                                              visualDensity: VisualDensity.compact,
                                              icon: const Icon(Icons.account_tree_outlined,
                                                  size: 15, color: VoxColors.textSecondary),
                                              onPressed: () => c.openThread(msg),
                                            ),
                                          if (isAuthor && msg.rollData == null && msg.pollData == null)
                                            IconButton(
                                              tooltip: 'Editar mensagem',
                                              visualDensity: VisualDensity.compact,
                                              icon: const Icon(Icons.edit_outlined,
                                                  size: 15, color: VoxColors.textSecondary),
                                              onPressed: () => _beginInlineEdit(msg),
                                            ),
                                          if (canPin)
                                            IconButton(
                                              tooltip: msg.pinned ? 'Desafixar' : 'Fixar mensagem',
                                              visualDensity: VisualDensity.compact,
                                              icon: Icon(
                                                msg.pinned
                                                    ? Icons.push_pin_rounded
                                                    : Icons.push_pin_outlined,
                                                size: 15,
                                                color: msg.pinned
                                                    ? VoxColors.ominiososGold
                                                    : VoxColors.textSecondary,
                                              ),
                                              onPressed: () => c.togglePinMessage(
                                                msg.id,
                                                inVoiceChat: widget.forVoiceSideChat,
                                              ),
                                            ),
                                          if (canDelete)
                                            IconButton(
                                              tooltip: 'Excluir mensagem',
                                              visualDensity: VisualDensity.compact,
                                              icon: const Icon(Icons.delete_outline_rounded,
                                                  size: 16, color: VoxColors.crimson),
                                              onPressed: () => widget.forVoiceSideChat
                                                  ? c.deleteVoiceChatMessage(msg.id)
                                                  : c.deleteMessage(msg.id),
                                            ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),

        // Typing indicator
        if (activeTyping != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
            child: Text(
              activeTyping,
              style: const TextStyle(color: VoxColors.textMuted, fontSize: 11),
            ),
          ),

        // @Mention Autocomplete Strip
        if (mentionCandidates.isNotEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 4, 14, 0),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: VoxColors.graphiteSidebar,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: VoxColors.graphiteBorder),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: mentionCandidates.map((m) {
                return InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => _insertMention(m.handle),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: VoxColors.graphiteElevated,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${m.name} (@${m.handle})',
                      style: const TextStyle(fontSize: 12, color: VoxColors.ominiososGold),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

        // Editing banner
        if (activeEdit != null)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 4, 14, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: VoxColors.graphiteSidebar,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
              border: Border.all(color: VoxColors.ominiososGold.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                const Icon(Icons.edit_rounded, size: 15, color: VoxColors.ominiososGold),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Editando registro (Enter para salvar)',
                    style: TextStyle(color: VoxColors.ominiososGold, fontSize: 12),
                  ),
                ),
                InkWell(
                  onTap: () {
                    c.setEditingTarget(null);
                    _msgCtrl.clear();
                    setState(() {});
                  },
                  child: const Icon(Icons.close_rounded, size: 16, color: VoxColors.textMuted),
                ),
              ],
            ),
          ),

        // Reply banner
        if (activeReply != null)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 4, 14, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: VoxColors.graphiteSidebar,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
            ),
            child: Row(
              children: [
                Icon(Icons.reply_rounded, size: 15, color: VoxColors.blurple),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Respondendo a ${activeReply.authorName}',
                    style: const TextStyle(color: VoxColors.textSecondary, fontSize: 12),
                  ),
                ),
                InkWell(
                  onTap: () => widget.forVoiceSideChat
                      ? c.setVoiceChatReplyTarget(null)
                      : c.setReplyTarget(null),
                  child: const Icon(Icons.close_rounded, size: 16, color: VoxColors.textMuted),
                ),
              ],
            ),
          ),

        // Pending attachment preview
        if (_pendingBytes != null)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: VoxColors.graphiteSidebar,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: VoxColors.graphiteBorder),
            ),
            child: Row(
              children: [
                if (_pendingIsImage)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.memory(_pendingBytes!, width: 48, height: 48, fit: BoxFit.cover),
                  )
                else
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: VoxColors.graphiteElevated,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.attach_file_rounded, color: VoxColors.ominiososGold),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _pendingName ?? 'anexo',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: VoxColors.textPrimary, fontSize: 12.5),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() {
                    _pendingBytes = null;
                    _pendingName = null;
                  }),
                  icon: const Icon(Icons.close_rounded, color: VoxColors.textMuted, size: 18),
                ),
              ],
            ),
          ),

        // Composer
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: VoxColors.graphiteElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: VoxColors.graphiteBorder),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Anexar imagem, ficha PDF ou arquivo',
                  visualDensity: VisualDensity.compact,
                  onPressed: _pickAttachment,
                  icon: const Icon(Icons.attach_file_rounded,
                      size: 20, color: VoxColors.textSecondary),
                ),
                IconButton(
                  tooltip: 'Bandeja de Dados RPG & Vampiro V5',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => showBadRollsDiceTrayDialog(
                    context,
                    c,
                    forVoiceSideChat: widget.forVoiceSideChat,
                  ),
                  icon: const Icon(Icons.casino_rounded,
                      size: 20, color: VoxColors.ominiososGold),
                ),
                IconButton(
                  tooltip: 'Criar Enquete / Plebiscito',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => showCreatePollDialog(
                    context,
                    c,
                    forVoiceSideChat: widget.forVoiceSideChat,
                  ),
                  icon: const Icon(Icons.poll_outlined,
                      size: 20, color: VoxColors.textSecondary),
                ),
                IconButton(
                  tooltip: 'Emojis Personalizados & GIFs',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => showEmojiAndGifPickerDialog(
                    context,
                    c,
                    onInsertUnicodeInChat: (emoji) {
                      _msgCtrl.text = '${_msgCtrl.text}$emoji';
                      _msgCtrl.selection =
                          TextSelection.collapsed(offset: _msgCtrl.text.length);
                    },
                    onSendCustomEmojiInChat: (ce) {
                      if (widget.forVoiceSideChat) {
                        c.sendVoiceChatExistingMedia(ce.rawFilename, caption: ':${ce.name}:');
                      } else {
                        c.sendExistingMediaUrl(ce.rawFilename, caption: ':${ce.name}:');
                      }
                    },
                    onSendGifInChat: (rawGifFilename) {
                      if (widget.forVoiceSideChat) {
                        c.sendVoiceChatExistingMedia(rawGifFilename);
                      } else {
                        c.sendExistingMediaUrl(rawGifFilename);
                      }
                    },
                  ),
                  icon: const Icon(Icons.gif_box_outlined,
                      size: 20, color: VoxColors.textSecondary),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    minLines: 1,
                    maxLines: prefs.sendWithEnter ? 1 : 4,
                    textInputAction:
                        prefs.sendWithEnter ? TextInputAction.send : TextInputAction.newline,
                    onChanged: (v) {
                      _updateMentionQuery(v);
                      if (widget.forVoiceSideChat) {
                        c.sendVoiceChatTyping();
                      } else {
                        c.sendTyping();
                      }
                    },
                    onSubmitted: prefs.sendWithEnter ? (_) => _send() : null,
                    style: TextStyle(color: VoxColors.textPrimary, fontSize: msgFontSize),
                    decoration: InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: widget.forVoiceSideChat
                          ? 'Mensagem ou /roll em ${widget.title}'
                          : (widget.isDm
                              ? 'Sussurrar para ${widget.title} (ou /roll 1d20)'
                              : 'Escrever em #${widget.title} (/roll, **negrito**, ||segredo||)'),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Enviar',
                  onPressed: _sending ? null : _send,
                  icon: _sending
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: VoxColors.blurple),
                        )
                      : Icon(Icons.send_rounded, color: VoxColors.blurple),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    if (!showThreadDrawer) return chatColumn;

    return Row(
      children: [
        Expanded(child: chatColumn),
        ThreadDrawerPanel(controller: c),
      ],
    );
  }
}
