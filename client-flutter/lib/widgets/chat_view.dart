import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'link_embed_preview.dart';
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
  int _lastMessageCount = 0;

  static const List<String> _ptMonths = [
    'janeiro',
    'fevereiro',
    'março',
    'abril',
    'maio',
    'junho',
    'julho',
    'agosto',
    'setembro',
    'outubro',
    'novembro',
    'dezembro',
  ];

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

  static String _formatPtDateDivider(DateTime localDt) {
    final month = _ptMonths[(localDt.month - 1).clamp(0, 11)];
    return '${localDt.day} de $month de ${localDt.year}';
  }

  static bool _isSameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return true;
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  static bool _shouldGroupWithPrevious(ChatMessage prev, ChatMessage curr) {
    if (prev.authorId != curr.authorId) return false;
    if (curr.replyToPreview != null ||
        curr.pinned ||
        curr.rollData != null ||
        curr.pollData != null ||
        prev.rollData != null ||
        prev.pollData != null) {
      return false;
    }
    if (prev.createdAt == null || curr.createdAt == null) return false;
    if (!_isSameDay(prev.createdAt, curr.createdAt)) return false;
    final diff = curr.createdAt!.difference(prev.createdAt!).inMinutes.abs();
    return diff < 5;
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

    _msgCtrl.clear();
    setState(() {
      _sending = true;
      _mentionQuery = null;
      _pendingBytes = null;
      _pendingName = null;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 180,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutQuart,
        );
      }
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

  void _showImageLightbox(BuildContext context, String resolvedUrl) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              minScale: 0.7,
              maxScale: 4.0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(resolvedUrl, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              right: 0,
              top: 0,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Abrir original no navegador',
                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    onPressed: () => openExternalUrl(context, resolvedUrl),
                    icon: const Icon(Icons.open_in_new_rounded, color: Colors.white, size: 19),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Fechar',
                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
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

  Widget _buildImageWidget(BuildContext context, ChatMessage msg, UserPreferences prefs) {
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

    final resolved = VoxConfig.resolveMediaUrl(msg.imageUrl);
    final maxW = widget.forVoiceSideChat ? 305.0 : 380.0;
    final maxH = widget.forVoiceSideChat ? 260.0 : 300.0;

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _showImageLightbox(context, resolved),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
            child: Image.network(
              resolved,
              fit: BoxFit.contain,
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
      ),
    );
  }

  Widget _buildDateDivider(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 1,
              color: VoxColors.graphiteBorder.withValues(alpha: 0.75),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: VoxColors.textMuted,
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 1,
              color: VoxColors.graphiteBorder.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }

  void _openPlusMenu(BuildContext context, Offset globalPos) async {
    final c = widget.controller;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) {
      await _pickAttachment();
      return;
    }

    final choice = await showMenu<String>(
      context: context,
      color: VoxColors.graphiteSidebar,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: VoxColors.graphiteBorder),
      ),
      position: RelativeRect.fromRect(
        Rect.fromLTWH(globalPos.dx, globalPos.dy - 140, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        const PopupMenuItem<String>(
          value: 'upload',
          child: Row(
            children: [
              Icon(Icons.upload_file_rounded, size: 18, color: VoxColors.ominiososCream),
              SizedBox(width: 10),
              Text('Enviar Imagem ou Arquivo', style: TextStyle(fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'dice',
          child: Row(
            children: [
              Icon(Icons.casino_rounded, size: 18, color: VoxColors.ominiososGold),
              SizedBox(width: 10),
              Text('Rolar Dados RPG & Vampiro V5', style: TextStyle(fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'poll',
          child: Row(
            children: [
              Icon(Icons.poll_outlined, size: 18, color: VoxColors.textSecondary),
              SizedBox(width: 10),
              Text('Criar Enquete / Plebiscito', style: TextStyle(fontSize: 13)),
            ],
          ),
        ),
      ],
    );

    if (!context.mounted) return;
    if (choice == 'upload') {
      await _pickAttachment();
    } else if (choice == 'dice') {
      showBadRollsDiceTrayDialog(context, c, forVoiceSideChat: widget.forVoiceSideChat);
    } else if (choice == 'poll') {
      showCreatePollDialog(context, c, forVoiceSideChat: widget.forVoiceSideChat);
    }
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
    final shortTimeFmt = DateFormat(prefs.use24HourTime ? 'HH:mm' : 'h:mm a');
    final fullStampFmt = DateFormat(
      prefs.use24HourTime ? 'dd/MM/yyyy HH:mm' : 'dd/MM/yyyy h:mm a',
    );
    final isCompactMode = prefs.chatDensity == ChatDensity.compact;
    final msgFontSize = (widget.forVoiceSideChat ? 13.5 : 14.0) * prefs.chatFontScale;
    final activeMessages = widget.forVoiceSideChat ? c.voiceChatMessages : c.messages;
    final activeReply = widget.forVoiceSideChat ? c.voiceChatReplyingTo : c.replyingTo;
    final activeEdit = c.editingMessage;
    final activeTyping = widget.forVoiceSideChat ? c.voiceChatTypingLabel : c.typingLabel;
    final isVoiceChannelTextOnly = !widget.forVoiceSideChat &&
        !widget.isDm &&
        c.selectedChannel?.type == ChannelType.voice;
    final showThreadDrawer = !widget.forVoiceSideChat &&
        !widget.isDm &&
        c.activeThreadParent != null &&
        MediaQuery.of(context).size.width >= 760;

    if (activeMessages.length != _lastMessageCount) {
      final grew = activeMessages.length > _lastMessageCount;
      _lastMessageCount = activeMessages.length;
      if (grew) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollCtrl.hasClients) {
            final nearBottom = _scrollCtrl.position.maxScrollExtent -
                    _scrollCtrl.position.pixels <
                260;
            if (nearBottom || _lastMessageCount <= 20) {
              _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
            }
          }
        });
      }
    }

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

    final avatarSize = widget.forVoiceSideChat ? 36.0 : 40.0;
    final horizPad = widget.forVoiceSideChat ? 14.0 : 16.0;

    final chatColumn = Column(
      children: [
        // Channel / DM / Docked Voice Chat Header (48px on voice side chat to align 1:1 with stage!)
        Container(
          height: widget.forVoiceSideChat ? 48 : 52,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: VoxColors.graphiteChat,
            border: Border(bottom: BorderSide(color: VoxColors.graphiteBorder)),
          ),
          child: Row(
            children: [
              Icon(
                (widget.forVoiceSideChat || isVoiceChannelTextOnly)
                    ? Icons.chat_bubble_rounded
                    : (widget.isDm ? Icons.alternate_email_rounded : Icons.tag_rounded),
                color: widget.forVoiceSideChat
                    ? VoxColors.textSecondary
                    : VoxColors.ominiososGold,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: VoxColors.textPrimary,
                        ),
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
                    ],
                  ],
                ),
              ),

              if (isVoiceChannelTextOnly && c.selectedChannel != null)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      backgroundColor: VoxColors.emeraldSoft,
                      foregroundColor: VoxColors.emerald,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    ),
                    onPressed: () => c.joinVoice(c.selectedChannel!),
                    icon: const Icon(Icons.volume_up_rounded, size: 15),
                    label: const Text(
                      'Entrar na Voz',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),

              // 1-on-1 DM Direct Voice/Video Call Button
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
                tooltip: 'Mensagens Fixadas',
                visualDensity: VisualDensity.compact,
                onPressed: () => showPinnedMessagesDialog(
                  context,
                  c,
                  forVoiceSideChat: widget.forVoiceSideChat,
                ),
                icon: const Icon(Icons.push_pin_outlined,
                    size: 17, color: VoxColors.textSecondary),
              ),
              if (!widget.isDm && !widget.forVoiceSideChat && c.selectedServer != null)
                IconButton(
                  tooltip: 'Buscar em todo o Santuário',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => showServerSearchDialog(context, c),
                  icon: const Icon(Icons.search_rounded,
                      size: 18, color: VoxColors.textSecondary),
                ),
              if (widget.onCloseSideChat != null)
                IconButton(
                  tooltip: 'Fechar bate-papo',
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
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: VoxColors.graphiteElevated,
                            shape: BoxShape.circle,
                            border: Border.all(color: VoxColors.graphiteBorder),
                          ),
                          child: Icon(
                            (widget.forVoiceSideChat || isVoiceChannelTextOnly)
                                ? Icons.chat_bubble_outline_rounded
                                : Icons.tag_rounded,
                            size: 28,
                            color: VoxColors.ominiososGold,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          (widget.forVoiceSideChat || isVoiceChannelTextOnly)
                              ? 'Bem-vindo ao chat de ${widget.title}!'
                              : (widget.isDm
                                  ? 'Conversa com ${widget.title}'
                                  : 'Bem-vindo a #${widget.title}'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: VoxColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          (widget.forVoiceSideChat || isVoiceChannelTextOnly)
                              ? 'Compartilhe links do YouTube, memes, imagens ou digite /roll 1d20 sem interromper quem está falando na call.'
                              : 'Comece a conversa, anexe arquivos ou digite /roll 1d20.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: VoxColors.textMuted,
                            fontSize: 12.5,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  itemCount: activeMessages.length,
                  itemBuilder: (context, idx) {
                    final msg = activeMessages[idx];
                    final prev = idx > 0 ? activeMessages[idx - 1] : null;
                    final showDateDivider = msg.createdAt != null &&
                        (prev == null || !_isSameDay(prev.createdAt, msg.createdAt));
                    final isGrouped = !isCompactMode &&
                        !showDateDivider &&
                        prev != null &&
                        _shouldGroupWithPrevious(prev, msg);

                    final isHovered = _hoveredMessageId == msg.id;
                    final shortTime = msg.createdAt != null
                        ? shortTimeFmt.format(msg.createdAt!.toLocal())
                        : '';
                    final fullStamp = msg.createdAt != null
                        ? fullStampFmt.format(msg.createdAt!.toLocal())
                        : '';
                    final isAuthor = msg.authorId == myId;
                    final canDelete = isAuthor || canMod;
                    final canPin = widget.isDm || isAuthor || canMod;
                    final authorColor = msg.authorRoleColor != null
                        ? VoxColors.fromHex(msg.authorRoleColor)
                        : VoxColors.textPrimary;
                    final isOptimistic = msg.id.startsWith('optimistic-');

                    final rowBody = MouseRegion(
                      onEnter: (_) => setState(() => _hoveredMessageId = msg.id),
                      onExit: (_) {
                        if (_hoveredMessageId == msg.id) {
                          setState(() => _hoveredMessageId = null);
                        }
                      },
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            margin: EdgeInsets.only(top: isGrouped ? 0 : 6),
                            color: msg.pinned
                                ? VoxColors.ominiososGold.withValues(alpha: 0.045)
                                : (isHovered
                                    ? VoxColors.graphiteDeepest.withValues(alpha: 0.45)
                                    : Colors.transparent),
                            padding: EdgeInsets.symmetric(
                              horizontal: horizPad,
                              vertical: isCompactMode ? 3.5 : (isGrouped ? 2.5 : 5.5),
                            ),
                            child: Opacity(
                              opacity: isOptimistic ? 0.68 : 1.0,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (!isCompactMode) ...[
                                    if (isGrouped)
                                      SizedBox(
                                        width: avatarSize,
                                        child: Padding(
                                          padding: const EdgeInsets.only(top: 3),
                                          child: Text(
                                            isHovered ? shortTime : '',
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              color: VoxColors.textMuted,
                                              fontFamily: 'JetBrainsMono',
                                            ),
                                          ),
                                        ),
                                      )
                                    else
                                      InkWell(
                                        borderRadius: BorderRadius.circular(99),
                                        onTap: () => _openAuthorProfile(context, msg),
                                        child: AvatarWithStatus(
                                          name: msg.authorName,
                                          colorHex: msg.authorAvatarColor,
                                          photoUrl: msg.authorPhotoUrl,
                                          avatarFrame: msg.authorAvatarFrame,
                                          size: avatarSize,
                                        ),
                                      ),
                                    const SizedBox(width: 11),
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
                                                  'MENSAGEM FIXADA',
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
                                                const Icon(
                                                  Icons.subdirectory_arrow_right_rounded,
                                                  size: 14,
                                                  color: VoxColors.textMuted,
                                                ),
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
                                                      color: VoxColors.textMuted,
                                                      fontSize: 11,
                                                    ),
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
                                                shortTime,
                                                style: const TextStyle(
                                                  color: VoxColors.textMuted,
                                                  fontSize: 10.5,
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
                                          if (!isGrouped)
                                            Wrap(
                                              spacing: 6,
                                              crossAxisAlignment: WrapCrossAlignment.center,
                                              children: [
                                                InkWell(
                                                  onTap: () => _openAuthorProfile(context, msg),
                                                  child: Text(
                                                    msg.authorName,
                                                    style: TextStyle(
                                                      fontWeight: FontWeight.w700,
                                                      fontSize: 13.5,
                                                      color: authorColor,
                                                    ),
                                                  ),
                                                ),
                                                if (!widget.forVoiceSideChat &&
                                                    msg.authorRoleName != null)
                                                  RoleBadge(
                                                    name: msg.authorRoleName!,
                                                    colorHex: msg.authorRoleColor ?? '#B8C3D9',
                                                  ),
                                                Text(
                                                  fullStamp,
                                                  style: const TextStyle(
                                                    color: VoxColors.textMuted,
                                                    fontSize: 11,
                                                    fontFamily: 'JetBrainsMono',
                                                  ),
                                                ),
                                                if (msg.edited)
                                                  const Text(
                                                    '(editado)',
                                                    style: TextStyle(
                                                      color: VoxColors.textMuted,
                                                      fontSize: 10.5,
                                                      fontStyle: FontStyle.italic,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          if (msg.content.isNotEmpty) ...[
                                            if (!isGrouped) const SizedBox(height: 2.5),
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
                                          _buildImageWidget(context, msg, prefs),

                                        if (prefs.showImagePreviews && msg.content.isNotEmpty)
                                          MessageLinkEmbeds(
                                            text: msg.content,
                                            hasUploadedImage:
                                                msg.imageUrl != null && msg.imageUrl!.isNotEmpty,
                                          ),

                                        if (msg.attachmentUrl != null &&
                                            msg.attachmentUrl!.isNotEmpty)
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
                                                  color: VoxColors.ominiososGold
                                                      .withValues(alpha: 0.4),
                                                ),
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
                                              final reacted =
                                                  myId != null && entry.value.contains(myId);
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
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Discord-style non-jumping floating top-right hover action bar!
                          if (isHovered && !isOptimistic)
                            Positioned(
                              right: 10,
                              top: -12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                decoration: BoxDecoration(
                                  color: VoxColors.graphiteSidebar,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: VoxColors.graphiteBorder),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black54,
                                      blurRadius: 10,
                                      offset: Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final quickEmoji in const ['👍', '🔥', '🎲'])
                                      InkWell(
                                        borderRadius: BorderRadius.circular(5),
                                        onTap: () => widget.forVoiceSideChat
                                            ? c.toggleVoiceChatReaction(msg.id, quickEmoji)
                                            : c.toggleReaction(msg.id, quickEmoji),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 5, vertical: 3),
                                          child: Text(quickEmoji,
                                              style: const TextStyle(fontSize: 13.5)),
                                        ),
                                      ),
                                    _HoverMiniAction(
                                      tooltip: 'Mais reações',
                                      icon: Icons.add_reaction_outlined,
                                      onTap: () => showEmojiAndGifPickerDialog(
                                        context,
                                        c,
                                        onPickReaction: (token) => widget.forVoiceSideChat
                                            ? c.toggleVoiceChatReaction(msg.id, token)
                                            : c.toggleReaction(msg.id, token),
                                      ),
                                    ),
                                    _HoverMiniAction(
                                      tooltip: 'Responder',
                                      icon: Icons.reply_rounded,
                                      onTap: () => widget.forVoiceSideChat
                                          ? c.setVoiceChatReplyTarget(msg)
                                          : c.setReplyTarget(msg),
                                    ),
                                    if (!widget.isDm && !widget.forVoiceSideChat)
                                      _HoverMiniAction(
                                        tooltip: 'Abrir Tópico',
                                        icon: Icons.account_tree_outlined,
                                        onTap: () => c.openThread(msg),
                                      ),
                                    if (isAuthor &&
                                        msg.rollData == null &&
                                        msg.pollData == null)
                                      _HoverMiniAction(
                                        tooltip: 'Editar',
                                        icon: Icons.edit_outlined,
                                        onTap: () => _beginInlineEdit(msg),
                                      ),
                                    if (canPin)
                                      _HoverMiniAction(
                                        tooltip: msg.pinned ? 'Desafixar' : 'Fixar',
                                        icon: msg.pinned
                                            ? Icons.push_pin_rounded
                                            : Icons.push_pin_outlined,
                                        color: msg.pinned ? VoxColors.ominiososGold : null,
                                        onTap: () => c.togglePinMessage(
                                          msg.id,
                                          inVoiceChat: widget.forVoiceSideChat,
                                        ),
                                      ),
                                    if (canDelete)
                                      _HoverMiniAction(
                                        tooltip: 'Excluir',
                                        icon: Icons.delete_outline_rounded,
                                        color: VoxColors.crimson,
                                        onTap: () => widget.forVoiceSideChat
                                            ? c.deleteVoiceChatMessage(msg.id)
                                            : c.deleteMessage(msg.id),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    );

                    if (!showDateDivider) return rowBody;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildDateDivider(_formatPtDateDivider(msg.createdAt!.toLocal())),
                        rowBody,
                      ],
                    );
                  },
                ),
        ),

        // Typing indicator
        if (activeTyping != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Text(
              activeTyping,
              style: const TextStyle(color: VoxColors.textMuted, fontSize: 11),
            ),
          ),

        // @Mention Autocomplete Strip
        if (mentionCandidates.isNotEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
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
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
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
                    'Editando mensagem (Enter para salvar)',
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
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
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
                    child: Image.memory(_pendingBytes!, width: 46, height: 46, fit: BoxFit.cover),
                  )
                else
                  Container(
                    width: 42,
                    height: 42,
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

        // Discord-style Clean Pill Composer (+ | Conversar em <Sala> | 🎲 😊)
        Padding(
          padding: EdgeInsets.fromLTRB(
            widget.forVoiceSideChat ? 10 : 14,
            8,
            widget.forVoiceSideChat ? 10 : 14,
            widget.forVoiceSideChat ? 12 : 14,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: VoxColors.graphiteElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: VoxColors.graphiteBorder),
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTapDown: (details) => _openPlusMenu(context, details.globalPosition),
                  child: Tooltip(
                    message: 'Enviar arquivo, enquete ou dados',
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: VoxColors.textSecondary.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          size: 17,
                          color: VoxColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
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
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: (widget.forVoiceSideChat || isVoiceChannelTextOnly)
                          ? 'Conversar em ${widget.title}'
                          : (widget.isDm
                              ? 'Conversar com @${widget.title}'
                              : 'Conversar em #${widget.title}'),
                      hintStyle: const TextStyle(color: VoxColors.textMuted, fontSize: 13.5),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Bandeja de Dados RPG & Vampiro V5',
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
                  tooltip: 'Emojis & GIFs',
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
                  icon: const Icon(Icons.emoji_emotions_outlined,
                      size: 19, color: VoxColors.textSecondary),
                ),
                if (_pendingBytes != null || !prefs.sendWithEnter)
                  IconButton(
                    tooltip: 'Enviar',
                    visualDensity: VisualDensity.compact,
                    onPressed: _sending ? null : _send,
                    icon: Icon(Icons.send_rounded, size: 18, color: VoxColors.blurple),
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

class _HoverMiniAction extends StatelessWidget {
  const _HoverMiniAction({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.color,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(
            icon,
            size: 15.5,
            color: color ?? VoxColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
