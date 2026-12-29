import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/config.dart';
import '../core/gif_studio.dart';
import '../core/preferences.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../state/app_controller.dart';
import 'common_widgets.dart';
import 'emoji_gif_studio.dart';
import 'friends_view.dart';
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
  Uint8List? _pendingImageBytes;
  String? _pendingImageName;
  bool _sending = false;
  String? _hoveredMessageId;

  @override
  void dispose() {
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final picked = await pickRawAnimatedOrStaticMedia();
      if (picked == null) return;
      setState(() {
        _pendingImageBytes = picked.bytes;
        _pendingImageName = picked.filename;
      });
    } catch (_) {}
  }

  Future<void> _send() async {
    if (_sending) return;
    final text = _msgCtrl.text;
    final bytes = _pendingImageBytes;
    final name = _pendingImageName;
    if (text.trim().isEmpty && bytes == null) return;

    setState(() => _sending = true);
    try {
      if (widget.forVoiceSideChat) {
        await widget.controller.sendVoiceChatMessage(
          text,
          imageBytes: bytes,
          imageName: name,
        );
      } else {
        await widget.controller.sendMessage(text, imageBytes: bytes, imageName: name);
      }
      _msgCtrl.clear();
      setState(() {
        _pendingImageBytes = null;
        _pendingImageName = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent + 120,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao enviar: $e'), backgroundColor: VoxColors.crimson),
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
          label: const Text('Personalizar Meu Perfil'),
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
      handle: msg.authorHandle.isNotEmpty ? msg.authorHandle : 'membro',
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

  Widget _buildAttachmentWidget(ChatMessage msg, UserPreferences prefs) {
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
                  'Imagem oculta pelas suas preferências — clique para revelar',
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
                'Imagem indisponível',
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
    final canMod = !widget.isDm && (c.myMembership?.canModerateMessages ?? false);
    final timeFmt = DateFormat(prefs.use24HourTime ? 'HH:mm' : 'h:mm a');
    final isCompactMode = prefs.chatDensity == ChatDensity.compact;
    final msgFontSize = 14.0 * prefs.chatFontScale;
    final activeMessages = widget.forVoiceSideChat ? c.voiceChatMessages : c.messages;
    final activeReply = widget.forVoiceSideChat ? c.voiceChatReplyingTo : c.replyingTo;
    final activeTyping = widget.forVoiceSideChat ? c.voiceChatTypingLabel : c.typingLabel;

    return Column(
      children: [
        // Channel header
        Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: VoxColors.graphiteChat,
            border: Border(bottom: BorderSide(color: VoxColors.graphiteDeepest)),
          ),
          child: Row(
            children: [
              Icon(
                widget.forVoiceSideChat
                    ? Icons.forum_rounded
                    : (widget.isDm ? Icons.alternate_email_rounded : Icons.tag_rounded),
                color: widget.forVoiceSideChat ? VoxColors.emerald : VoxColors.textMuted,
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
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: VoxColors.graphiteElevated,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            widget.forVoiceSideChat
                                ? Icons.forum_outlined
                                : (widget.isDm ? Icons.chat_bubble_outline : Icons.tag_rounded),
                            size: 30,
                            color: VoxColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          widget.forVoiceSideChat
                              ? 'Chat de voz: ${widget.title}'
                              : (widget.isDm
                                  ? 'Início da conversa com ${widget.title}'
                                  : 'Bem-vindo a #${widget.title}!'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.forVoiceSideChat
                              ? 'Mande links, memes ou imagens para quem está na call!'
                              : 'Envie a primeira mensagem, uma imagem ou reaja com emoji.',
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
                    final canDelete = !widget.isDm && (msg.authorId == myId || canMod);
                    final authorColor = msg.authorRoleColor != null
                        ? VoxColors.fromHex(msg.authorRoleColor)
                        : VoxColors.textPrimary;

                    return MouseRegion(
                      onEnter: (_) => setState(() => _hoveredMessageId = msg.id),
                      onExit: (_) => setState(() => _hoveredMessageId = null),
                      child: Container(
                        color: isHovered
                            ? VoxColors.graphiteDeepest.withValues(alpha: 0.32)
                            : Colors.transparent,
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: isCompactMode ? 3.5 : 6,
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
                                  if (msg.replyToPreview != null)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.subdirectory_arrow_right_rounded,
                                              size: 14, color: VoxColors.textMuted),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${msg.replyToAuthorName ?? 'Alguém'}: ',
                                            style: TextStyle(
                                              color: VoxColors.blurple,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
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
                                          child: SelectableText(
                                            msg.content,
                                            style: TextStyle(
                                              color: VoxColors.textPrimary,
                                              fontSize: msgFontSize,
                                              height: 1.4,
                                            ),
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
                                              fontWeight: FontWeight.w600,
                                              fontSize: 14,
                                              color: authorColor,
                                            ),
                                          ),
                                        ),
                                        if (msg.authorRoleName != null) ...[
                                          const SizedBox(width: 6),
                                          RoleBadge(
                                            name: msg.authorRoleName!,
                                            colorHex: msg.authorRoleColor ?? '#949BA4',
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
                                      ],
                                    ),
                                    if (msg.content.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      SelectableText(
                                        msg.content,
                                        style: TextStyle(
                                          color: VoxColors.textPrimary,
                                          fontSize: msgFontSize,
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ],
                                  if (msg.imageUrl != null && msg.imageUrl!.isNotEmpty)
                                    _buildAttachmentWidget(msg, prefs),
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
                                      child: Row(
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
                                          const SizedBox(width: 8),
                                          IconButton(
                                            tooltip: 'Responder',
                                            visualDensity: VisualDensity.compact,
                                            icon: const Icon(Icons.reply_rounded,
                                                size: 16, color: VoxColors.textSecondary),
                                            onPressed: () => widget.forVoiceSideChat
                                                ? c.setVoiceChatReplyTarget(msg)
                                                : c.setReplyTarget(msg),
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
        // Pending image preview
        if (_pendingImageBytes != null)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: VoxColors.graphiteSidebar,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child:
                      Image.memory(_pendingImageBytes!, width: 52, height: 52, fit: BoxFit.cover),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _pendingImageName ?? 'imagem.jpg',
                    style: const TextStyle(color: VoxColors.textSecondary, fontSize: 12),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() {
                    _pendingImageBytes = null;
                    _pendingImageName = null;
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
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: VoxColors.graphiteElevated,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Enviar imagem ou GIF',
                  onPressed: _pickImage,
                  icon: const Icon(Icons.add_photo_alternate_rounded,
                      color: VoxColors.textSecondary),
                ),
                IconButton(
                  tooltip: 'Emojis Personalizados & GIFs Animados',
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
                  icon: const Icon(Icons.gif_box_outlined, color: VoxColors.textSecondary),
                ),
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    minLines: 1,
                    maxLines: prefs.sendWithEnter ? 1 : 4,
                    textInputAction:
                        prefs.sendWithEnter ? TextInputAction.send : TextInputAction.newline,
                    onChanged: (_) =>
                        widget.forVoiceSideChat ? c.sendVoiceChatTyping() : c.sendTyping(),
                    onSubmitted: prefs.sendWithEnter ? (_) => _send() : null,
                    style: TextStyle(color: VoxColors.textPrimary, fontSize: msgFontSize),
                    decoration: InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: widget.forVoiceSideChat
                          ? 'Mensagem em ${widget.title}'
                          : (widget.isDm
                              ? 'Conversar com ${widget.title}'
                              : 'Conversar em #${widget.title}'),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Enviar mensagem',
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
  }
}
