import 'package:flutter/material.dart';
import '../core/security.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../state/app_controller.dart';
import 'common_widgets.dart';
import 'dialogs.dart';

/// Discord-style Friends Hub (`Online`, `Todos`, `Pendentes`, `Bloqueados`, `Adicionar Amigo`).
class FriendsHubView extends StatefulWidget {
  const FriendsHubView({super.key, required this.controller});
  final AppController controller;

  @override
  State<FriendsHubView> createState() => _FriendsHubViewState();
}

class _FriendsHubViewState extends State<FriendsHubView> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _addHandleCtrl = TextEditingController();
  bool _sendingRequest = false;
  String? _addFeedbackMessage;
  bool _addFeedbackSuccess = true;
  String _filterQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    _addHandleCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitFriendRequest([String? explicitHandle]) async {
    final raw = (explicitHandle ?? _addHandleCtrl.text).trim();
    if (raw.isEmpty || _sendingRequest) return;

    setState(() {
      _sendingRequest = true;
      _addFeedbackMessage = null;
    });

    try {
      final msg = await widget.controller.sendFriendRequest(handle: raw);
      if (!mounted) return;
      setState(() {
        _addFeedbackSuccess = true;
        _addFeedbackMessage = msg;
        if (explicitHandle == null) {
          _addHandleCtrl.clear();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _addFeedbackSuccess = false;
        _addFeedbackMessage = SecuritySanitizer.redact(e);
      });
    } finally {
      if (mounted) {
        setState(() => _sendingRequest = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final tab = c.activeFriendsTab;
    final pendingCount = c.pendingFriendsCount;
    final isCompact = MediaQuery.of(context).size.width < 680;

    return Container(
      color: VoxColors.graphiteChat,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Discord Friends Navigation Bar
          Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: VoxColors.graphiteChat,
              border: Border(bottom: BorderSide(color: VoxColors.graphiteDeepest)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Icon(Icons.people_alt_rounded, color: VoxColors.textMuted, size: 22),
                  const SizedBox(width: 8),
                  const Text(
                    'Amigos',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
                  ),
                  const SizedBox(width: 14),
                  Container(width: 1, height: 22, color: VoxColors.graphiteBorder),
                  const SizedBox(width: 12),
                  _TabPill(
                    label: 'Online',
                    selected: tab == FriendsTab.online,
                    onTap: () => c.setFriendsTab(FriendsTab.online),
                  ),
                  const SizedBox(width: 6),
                  _TabPill(
                    label: 'Todos',
                    selected: tab == FriendsTab.all,
                    onTap: () => c.setFriendsTab(FriendsTab.all),
                  ),
                  const SizedBox(width: 6),
                  _TabPill(
                    label: 'Pendentes',
                    badgeCount: pendingCount,
                    selected: tab == FriendsTab.pending,
                    onTap: () => c.setFriendsTab(FriendsTab.pending),
                  ),
                  const SizedBox(width: 6),
                  _TabPill(
                    label: 'Bloqueados',
                    selected: tab == FriendsTab.blocked,
                    onTap: () => c.setFriendsTab(FriendsTab.blocked),
                  ),
                  const SizedBox(width: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => c.setFriendsTab(FriendsTab.add),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: tab == FriendsTab.add
                            ? VoxColors.emerald.withValues(alpha: 0.18)
                            : VoxColors.emerald,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Adicionar Amigo',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: tab == FriendsTab.add ? VoxColors.emerald : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Content Area
          Expanded(
            child: tab == FriendsTab.add
                ? _buildAddFriendPane(context, c, isCompact)
                : _buildFriendsListPane(context, c, tab),
          ),
        ],
      ),
    );
  }

  Widget _buildAddFriendPane(BuildContext context, AppController c, bool isCompact) {
    // Suggest server members who aren't already friends or self
    final meId = c.currentUser?.id;
    final suggestions = c.members.where((m) {
      if (m.userId == meId) return false;
      final rel = c.relationWith(m.userId);
      return rel == 'NONE';
    }).toList();

    return ListView(
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 16 : 28, vertical: 22),
      children: [
        const Text(
          'ADICIONAR AMIGO',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
            fontFamily: 'SpaceGrotesk',
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Adicione aliados e membros da sua mesa usando o @iniciado deles no BadRolls (ex.: @zambs).',
          style: TextStyle(fontSize: 13, color: VoxColors.textSecondary),
        ),
        const SizedBox(height: 16),

        // Discord-style Add Friend Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: VoxColors.graphiteDeepest,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _addFeedbackMessage == null
                  ? VoxColors.blurple.withValues(alpha: 0.55)
                  : (_addFeedbackSuccess ? VoxColors.emerald : VoxColors.crimson),
              width: 1.4,
            ),
          ),
          child: Row(
            children: [
              const Text(
                '@',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: VoxColors.textMuted,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _addHandleCtrl,
                  onSubmitted: (_) => _submitFriendRequest(),
                  decoration: const InputDecoration(
                    hintText: 'Digite o usuário do seu amigo',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _sendingRequest ? null : () => _submitFriendRequest(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: VoxColors.blurple,
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 12 : 16,
                    vertical: 10,
                  ),
                ),
                child: _sendingRequest
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        isCompact ? 'Enviar' : 'Enviar pedido de amizade',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
              ),
            ],
          ),
        ),

        if (_addFeedbackMessage != null) ...[
          const SizedBox(height: 10),
          Text(
            _addFeedbackMessage!,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _addFeedbackSuccess ? VoxColors.emerald : VoxColors.crimson,
            ),
          ),
        ],

        if (c.currentUser != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: VoxColors.graphiteSidebar,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: VoxColors.graphiteBorder),
            ),
            child: Row(
              children: [
                Icon(Icons.alternate_email_rounded, size: 18, color: VoxColors.blurple),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Seu usuário para passar aos amigos: @${c.currentUser!.handle}',
                    style: const TextStyle(fontSize: 12.5, color: VoxColors.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        ],

        if (suggestions.isNotEmpty) ...[
          const SizedBox(height: 28),
          Text(
            'PESSOAS NO SERVIDOR ${c.selectedServer?.name.toUpperCase() ?? ''} — ${suggestions.length}',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              fontFamily: 'JetBrainsMono',
              color: VoxColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          ...suggestions.map(
            (m) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: VoxColors.graphiteSidebar,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: VoxColors.graphiteBorder),
              ),
              child: Row(
                children: [
                  AvatarWithStatus(
                    name: m.displayName,
                    colorHex: m.avatarColor,
                    photoUrl: m.photoUrl,
                    avatarFrame: m.avatarFrame,
                    size: 38,
                    status: m.status,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        Text(
                          '@${m.handle}',
                          style: const TextStyle(fontSize: 12, color: VoxColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: VoxColors.emerald,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    onPressed: _sendingRequest ? null : () => _submitFriendRequest(m.handle),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                    label: const Text('Adicionar', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFriendsListPane(BuildContext context, AppController c, FriendsTab tab) {
    List<FriendshipEntry> items;
    String sectionTitle;
    String emptyText;

    switch (tab) {
      case FriendsTab.online:
        items = c.onlineFriends;
        sectionTitle = 'ONLINE — ${items.length}';
        emptyText = 'Nenhum amigo online agora. Que tal adicionar amigos pelo @usuário?';
        break;
      case FriendsTab.all:
        items = [...c.friends]
          ..sort((a, b) {
            final aOn = a.user.status != PresenceStatus.offline ? 0 : 1;
            final bOn = b.user.status != PresenceStatus.offline ? 0 : 1;
            if (aOn != bOn) return aOn.compareTo(bOn);
            return a.user.displayName
                .toLowerCase()
                .compareTo(b.user.displayName.toLowerCase());
          });
        sectionTitle = 'TODOS OS AMIGOS • ${items.length}';
        emptyText = 'Sua lista de amigos ainda está vazia. Clique em "Adicionar Amigo"!';
        break;
      case FriendsTab.pending:
        items = [...c.incomingFriendRequests, ...c.outgoingFriendRequests];
        sectionTitle = 'PENDENTES — ${items.length}';
        emptyText = 'Não há nenhum pedido de amizade pendente no momento.';
        break;
      case FriendsTab.blocked:
        items = c.blockedUsers;
        sectionTitle = 'BLOQUEADOS — ${items.length}';
        emptyText = 'Você não bloqueou ninguém.';
        break;
      case FriendsTab.add:
        items = const [];
        sectionTitle = '';
        emptyText = '';
        break;
    }

    final q = _filterQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      items = items
          .where((f) =>
              f.user.displayName.toLowerCase().contains(q) ||
              f.user.handle.toLowerCase().contains(q))
          .toList();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search Bar
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _filterQuery = v),
            decoration: InputDecoration(
              hintText: 'Buscar amigos',
              prefixIcon: const Icon(Icons.search_rounded, size: 19, color: VoxColors.textMuted),
              suffixIcon: _filterQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 17),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _filterQuery = '');
                      },
                    )
                  : null,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            sectionTitle,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              fontFamily: 'JetBrainsMono',
              color: VoxColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: VoxColors.graphiteBorder),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.group_outlined, size: 52, color: VoxColors.textMuted),
                        const SizedBox(height: 12),
                        Text(
                          emptyText,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: VoxColors.textSecondary, fontSize: 13.5),
                        ),
                        if (tab == FriendsTab.online || tab == FriendsTab.all) ...[
                          const SizedBox(height: 14),
                          ElevatedButton.icon(
                            onPressed: () => c.setFriendsTab(FriendsTab.add),
                            icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                            label: const Text('Adicionar Amigo'),
                          ),
                        ],
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: items.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: VoxColors.graphiteBorder),
                    itemBuilder: (_, idx) => _FriendRowTile(
                      entry: items[idx],
                      controller: c,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? VoxColors.graphiteElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? VoxColors.textPrimary : VoxColors.textSecondary,
              ),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: VoxColors.crimson,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '$badgeCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FriendRowTile extends StatelessWidget {
  const _FriendRowTile({required this.entry, required this.controller});
  final FriendshipEntry entry;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final u = entry.user;
    final isOffline = entry.relation == 'FRIEND' && u.status == PresenceStatus.offline;
    final inVoiceRoom =
        entry.relation == 'FRIEND' ? controller.voiceChannelWhereUserIs(u.id) : null;
    final subLabel = entry.relation == 'INCOMING'
        ? 'Pedido de amizade recebido'
        : entry.relation == 'OUTGOING'
            ? 'Pedido de amizade enviado'
            : entry.relation == 'BLOCKED'
                ? 'Bloqueado'
                : inVoiceRoom != null
                    ? '🔊 Na call: ${inVoiceRoom.name}'
                    : (isOffline ? 'Offline' : u.formattedStatusLine);

    return Opacity(
      opacity: isOffline ? 0.58 : 1.0,
      child: InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => showUserProfileDialog(
        context,
        displayName: u.displayName,
        handle: u.handle,
        avatarColor: u.avatarColor,
        photoUrl: u.photoUrl,
        bannerColor: u.bannerColor,
        bannerUrl: u.bannerUrl,
        bannerStyle: u.bannerStyle,
        profileFlag: u.profileFlag,
        avatarFrame: u.avatarFrame,
        pronouns: u.pronouns,
        bio: u.bio,
        status: u.status,
        statusEmoji: u.statusEmoji,
        customStatus: u.customStatus,
        createdAt: u.createdAt,
        trailingAction: buildProfileFriendshipActions(context, controller, u.id, u.handle),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            AvatarWithStatus(
              name: u.displayName,
              colorHex: u.avatarColor,
              photoUrl: u.photoUrl,
              avatarFrame: u.avatarFrame,
              size: 40,
              status: entry.relation == 'BLOCKED' ? null : u.status,
              statusCutoutColor: VoxColors.graphiteChat,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          u.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '@${u.handle}',
                        style: const TextStyle(fontSize: 12, color: VoxColors.textMuted),
                      ),
                      if (u.profileFlag.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        ProfileFlagBadge(flagId: u.profileFlag, width: 15, height: 10),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: inVoiceRoom != null ? FontWeight.w700 : FontWeight.w400,
                      color: (entry.relation == 'INCOMING' || inVoiceRoom != null)
                          ? VoxColors.emerald
                          : VoxColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),

            // Trailing Actions
            if (entry.relation == 'FRIEND') ...[
              _RoundIconBtn(
                tooltip: 'Mensagem Direta',
                icon: Icons.chat_bubble_rounded,
                onTap: () => controller.startDmWith(u.id),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                tooltip: 'Mais opções',
                color: VoxColors.graphiteDeepest,
                onSelected: (val) {
                  if (val == 'remove') {
                    controller.removeOrDeclineFriendship(entry.id);
                  } else if (val == 'block') {
                    controller.blockUserAccount(u.id);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'remove',
                    child: Text('Remover amigo', style: TextStyle(color: VoxColors.crimson)),
                  ),
                  PopupMenuItem(
                    value: 'block',
                    child: Text('Bloquear usuário', style: TextStyle(color: VoxColors.crimson)),
                  ),
                ],
                child: const _RoundIconBtn(
                  tooltip: 'Mais opções',
                  icon: Icons.more_vert_rounded,
                ),
              ),
            ] else if (entry.relation == 'INCOMING') ...[
              _RoundIconBtn(
                tooltip: 'Aceitar pedido',
                icon: Icons.check_rounded,
                hoverColor: VoxColors.emerald,
                iconColor: VoxColors.emerald,
                onTap: () => controller.acceptFriendRequest(entry.id),
              ),
              const SizedBox(width: 8),
              _RoundIconBtn(
                tooltip: 'Recusar pedido',
                icon: Icons.close_rounded,
                hoverColor: VoxColors.crimson,
                iconColor: VoxColors.crimson,
                onTap: () => controller.removeOrDeclineFriendship(entry.id),
              ),
            ] else if (entry.relation == 'OUTGOING') ...[
              _RoundIconBtn(
                tooltip: 'Cancelar pedido',
                icon: Icons.close_rounded,
                iconColor: VoxColors.crimson,
                onTap: () => controller.removeOrDeclineFriendship(entry.id),
              ),
            ] else if (entry.relation == 'BLOCKED') ...[
              TextButton(
                onPressed: () => controller.removeOrDeclineFriendship(entry.id),
                child: const Text('Desbloquear'),
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

class _RoundIconBtn extends StatelessWidget {
  const _RoundIconBtn({
    required this.tooltip,
    required this.icon,
    this.onTap,
    this.iconColor,
    this.hoverColor,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Color? hoverColor;

  @override
  Widget build(BuildContext context) {
    final child = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: VoxColors.graphiteSidebar,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 18, color: iconColor ?? VoxColors.textSecondary),
    );
    if (onTap == null) return child;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        hoverColor: hoverColor?.withValues(alpha: 0.2),
        onTap: onTap,
        child: child,
      ),
    );
  }
}

/// Reusable action row for user profile cards (DM + Add/Accept Friend button!).
Widget buildProfileFriendshipActions(
  BuildContext context,
  AppController c,
  String targetUserId,
  String targetHandle,
) {
  final rel = c.relationWith(targetUserId);
  final entry = c.friendshipWith(targetUserId);

  return Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      ElevatedButton.icon(
        onPressed: () {
          Navigator.pop(context);
          c.startDmWith(targetUserId);
        },
        icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
        label: const Text('Enviar DM'),
      ),
      if (rel == 'NONE')
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: VoxColors.emerald),
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            Navigator.pop(context);
            try {
              final msg = await c.sendFriendRequest(userId: targetUserId);
              messenger.showSnackBar(SnackBar(content: Text(msg)));
            } catch (e) {
              messenger.showSnackBar(
                SnackBar(content: Text(SecuritySanitizer.redact(e))),
              );
            }
          },
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
          label: const Text('Pedir Amizade'),
        )
      else if (rel == 'INCOMING' && entry != null)
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: VoxColors.emerald),
          onPressed: () {
            Navigator.pop(context);
            c.acceptFriendRequest(entry.id);
          },
          icon: const Icon(Icons.check_rounded, size: 16),
          label: const Text('Aceitar Amizade'),
        )
      else if (rel == 'OUTGOING')
        OutlinedButton.icon(
          onPressed: null,
          icon: const Icon(Icons.hourglass_top_rounded, size: 15),
          label: const Text('Pedido Enviado'),
        )
      else if (rel == 'FRIEND')
        OutlinedButton.icon(
          onPressed: null,
          icon: const Icon(Icons.check_circle_outline_rounded,
              size: 15, color: VoxColors.emerald),
          label: const Text('Amigos', style: TextStyle(color: VoxColors.emerald)),
        ),
    ],
  );
}
