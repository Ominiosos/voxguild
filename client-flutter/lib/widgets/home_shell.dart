import 'package:flutter/material.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/voice_service.dart';
import '../state/app_controller.dart';
import 'account_dialogs.dart';
import 'audio_settings_dialog.dart';
import 'badrolls_features.dart';
import 'chat_view.dart';
import 'common_widgets.dart';
import 'dialogs.dart';
import 'friends_view.dart';
import 'ominiosos_branding.dart';
import 'overview_home_view.dart';
import 'user_settings_dialog.dart';
import 'voice_view.dart';

class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 920;
    final showMembersRail = width >= 1180 && controller.activeSection == ActiveSection.server;

    final sidebar = _buildSidebar(context, closeDrawerOnTap: !isDesktop);
    final serverRail = _buildServerRail(context);
    final mainStage = Column(
      children: [
        if (controller.incomingDmCall != null)
          _IncomingDmCallBanner(controller: controller),
        if (controller.availableUpdate?.isNewerThanCurrent == true)
          _UpdateReadyBanner(controller: controller),
        if (controller.activeAlert != null) _GlobalAlertBar(controller: controller),
        Expanded(child: _buildMainStage(context)),
      ],
    );

    if (!isDesktop) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: VoxColors.graphiteSidebar,
          title: Text(
            controller.activeSection == ActiveSection.dms
                ? (controller.viewingOverviewHub
                    ? 'Início'
                    : (controller.viewingFriendsHub
                        ? 'Amigos'
                        : (controller.selectedDm?.peer.displayName ?? 'Mensagens Diretas')))
                : (controller.selectedServer?.name ?? 'Sussurros'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: 'Início e Resumo',
              icon: Icon(
                Icons.explore_rounded,
                color: controller.activeSection == ActiveSection.dms &&
                        controller.viewingOverviewHub
                    ? VoxColors.ominiososGold
                    : null,
              ),
              onPressed: () => controller.openDmSection(),
            ),
            Stack(
              clipBehavior: Clip.none,
              children: [
                IconButton(
                  tooltip: 'Amigos',
                  icon: Icon(
                    Icons.people_alt_rounded,
                    color: controller.activeSection == ActiveSection.dms &&
                            controller.viewingFriendsHub
                        ? VoxColors.ominiososGold
                        : null,
                  ),
                  onPressed: () => controller.openFriendsHub(),
                ),
                if (controller.pendingFriendsCount > 0)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: VoxColors.crimson,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${controller.pendingFriendsCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (controller.activeSection == ActiveSection.server &&
                controller.selectedServer != null) ...[
              Builder(
                builder: (innerCtx) => IconButton(
                  tooltip: 'Iniciados do Santuário',
                  icon: const Icon(Icons.group_outlined),
                  onPressed: () => Scaffold.of(innerCtx).openEndDrawer(),
                ),
              ),
              IconButton(
                tooltip: 'Configurações do Santuário',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => showServerSettingsDialog(context, controller),
              ),
            ],
            IconButton(
              tooltip: 'Configurações de Usuário',
              icon: const Icon(Icons.settings_rounded),
              onPressed: () => showUserSettingsDialog(
                context,
                controller,
                initialTab: SettingsTab.account,
              ),
            ),
          ],
        ),
        drawer: Drawer(
          width: 326,
          backgroundColor: VoxColors.graphiteSidebar,
          child: SafeArea(
            child: Row(
              children: [
                serverRail,
                Expanded(child: sidebar),
              ],
            ),
          ),
        ),
        endDrawer: controller.activeSection == ActiveSection.server &&
                controller.selectedServer != null
            ? Drawer(
                width: 268,
                backgroundColor: VoxColors.graphiteSidebar,
                child: SafeArea(child: _buildMembersRail(context)),
              )
            : null,
        body: SafeArea(top: false, child: mainStage),
      );
    }

    return Scaffold(
      body: OminiososTopographicBackdrop(
        lineOpacity: 0.038,
        child: Row(
          children: [
            serverRail,
            SizedBox(width: 264, child: sidebar),
            Expanded(child: mainStage),
            if (showMembersRail) SizedBox(width: 244, child: _buildMembersRail(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildServerRail(BuildContext context) {
    final c = controller;
    return Container(
      width: 84,
      decoration: BoxDecoration(
        color: VoxColors.graphiteDeepest,
        border: Border(right: BorderSide(color: VoxColors.graphiteBorder)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        children: [
          // Frameless, pure-transparent, oversized BadRolls Golden Crest (NO black square!)
          _BadRollsFloatingCrestButton(
            selected: c.activeSection == ActiveSection.dms,
            badgeCount: c.pendingFriendsCount,
            onTap: c.openDmSection,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Divider(
              height: 1,
              color: VoxColors.ominiososGold.withValues(alpha: 0.28),
            ),
          ),
          Expanded(
            child: ListView.separated(
              itemCount: c.servers.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, idx) {
                final s = c.servers[idx];
                return ServerRailTile(
                  label: s.iconInitials,
                  tooltip: s.name,
                  colorHex: s.accentColor,
                  imageUrl: s.iconUrl,
                  selected: c.activeSection == ActiveSection.server && c.selectedServer?.id == s.id,
                  onTap: () => c.selectServer(s),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          ServerRailTile(
            label: '+',
            tooltip: 'Fundar novo Santuário',
            icon: Icons.add_rounded,
            selected: false,
            colorHex: '#FFC400',
            onTap: () => showCreateServerDialog(context, c),
          ),
          const SizedBox(height: 6),
          ServerRailTile(
            label: 'IN',
            tooltip: 'Ingressar com código de convite',
            icon: Icons.vpn_key_outlined,
            selected: false,
            onTap: () => showJoinInviteDialog(context, c),
          ),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Divider(
              height: 1,
              color: VoxColors.graphiteBorder.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 14),
          const Tooltip(
            message: 'Ominiosos • Sociedade Secreta',
            child: Center(
              child: OminiososMonogram(height: 22, opacity: 0.88),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildSidebar(BuildContext context, {bool closeDrawerOnTap = false}) {
    final c = controller;
    final me = c.currentUser;
    final canManageCh = c.myMembership?.canManageChannels == true ||
        c.selectedServer?.ownerId == me?.id;

    return Container(
      decoration: BoxDecoration(
        color: VoxColors.graphiteSidebar,
        border: Border(right: BorderSide(color: VoxColors.graphiteBorder)),
      ),
      child: Column(
        children: [
          // Header (with optional Server Banner!)
          if (c.activeSection == ActiveSection.server && c.selectedServer != null)
            _buildServerSidebarHeader(context, c, canManageCh)
          else
            Container(
              height: 56,
              padding: const EdgeInsets.only(left: 24, right: 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: VoxColors.graphiteBorder)),
              ),
              child: Row(
                children: [
                  const OminiososWordmark(fontSize: 12.5),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Nova Mensagem Direta',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add_comment_outlined,
                        size: 18, color: VoxColors.textSecondary),
                    onPressed: () => showNewDmDialog(context, c),
                  ),
                ],
              ),
            ),

          // Sidebar Body
          Expanded(
            child: c.activeSection == ActiveSection.dms
                ? ListView(
                    padding: const EdgeInsets.all(8),
                    children: [
                      ListTile(
                        dense: true,
                        selected: c.viewingOverviewHub,
                        selectedTileColor: VoxColors.graphiteElevated,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        leading: Icon(
                          Icons.explore_rounded,
                          size: 20,
                          color: c.viewingOverviewHub
                              ? VoxColors.ominiososGold
                              : VoxColors.textSecondary,
                        ),
                        title: Text(
                          'Início',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: c.viewingOverviewHub
                                ? VoxColors.textPrimary
                                : VoxColors.textSecondary,
                          ),
                        ),
                        onTap: () {
                          c.openDmSection();
                          if (closeDrawerOnTap) Navigator.pop(context);
                        },
                      ),
                      const SizedBox(height: 2),
                      ListTile(
                        dense: true,
                        selected: c.viewingFriendsHub,
                        selectedTileColor: VoxColors.graphiteElevated,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        leading: Icon(
                          Icons.people_alt_rounded,
                          size: 20,
                          color: c.viewingFriendsHub
                              ? VoxColors.ominiososGold
                              : VoxColors.textSecondary,
                        ),
                        title: Text(
                          'Amigos',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: c.viewingFriendsHub
                                ? VoxColors.textPrimary
                                : VoxColors.textSecondary,
                          ),
                        ),
                        trailing: c.pendingFriendsCount > 0
                            ? Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: VoxColors.crimson,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  '${c.pendingFriendsCount}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              )
                            : null,
                        onTap: () {
                          c.openFriendsHub();
                          if (closeDrawerOnTap) Navigator.pop(context);
                        },
                      ),
                      const SizedBox(height: 10),
                      const _SectionLabel('SUSSURROS DIRETOS'),
                      ...c.dmThreads.map((t) {
                        final selected = !c.viewingOverviewHub &&
                            !c.viewingFriendsHub &&
                            c.selectedDm?.id == t.id;
                        return ListTile(
                          dense: true,
                          selected: selected,
                          selectedTileColor: VoxColors.graphiteElevated,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          leading: AvatarWithStatus(
                            name: t.peer.displayName,
                            colorHex: t.peer.avatarColor,
                            photoUrl: t.peer.photoUrl,
                            avatarFrame: t.peer.avatarFrame,
                            size: 32,
                            status: t.peer.status,
                          ),
                          title: Text(
                            t.peer.displayName,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          subtitle: t.lastMessagePreview.isNotEmpty
                              ? Text(
                                  t.lastMessagePreview,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11, color: VoxColors.textMuted),
                                )
                              : null,
                          onTap: () {
                            c.selectDmThread(t);
                            if (closeDrawerOnTap) Navigator.pop(context);
                          },
                        );
                      }),
                    ],
                  )
                : c.selectedServer == null
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(18),
                          child: Text(
                            'Funde um Santuário ou use um código secreto na coluna à esquerda.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: VoxColors.textMuted, fontSize: 12),
                          ),
                        ),
                      )
                    : _buildCategorizedChannelsList(context, c, canManageCh, closeDrawerOnTap),
          ),

          if (c.activeVoiceChannel != null) _VoiceMiniBar(controller: c),

          if (me != null)
            Container(
              height: 60,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: VoxColors.graphiteDeepest,
                border: Border(top: BorderSide(color: VoxColors.graphiteBorder)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => showQuickUserPopover(context, c),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                        child: Row(
                          children: [
                            AvatarWithStatus(
                              name: me.displayName,
                              colorHex: me.avatarColor,
                              photoUrl: me.photoUrl,
                              avatarFrame: me.avatarFrame,
                              size: 36,
                              status: me.status,
                              statusCutoutColor: VoxColors.graphiteDeepest,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    me.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13, fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    me.formattedStatusLine,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 11, color: VoxColors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Microfone & Áudio',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.mic_none_rounded,
                        size: 18, color: VoxColors.textSecondary),
                    onPressed: () => showAudioSettingsDialog(context, c),
                  ),
                  IconButton(
                    tooltip: 'Configurações de Usuário',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.settings_rounded,
                        size: 18, color: VoxColors.textSecondary),
                    onPressed: () => showUserSettingsDialog(
                      context,
                      c,
                      initialTab: SettingsTab.account,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildServerSidebarHeader(BuildContext context, AppController c, bool canManageCh) {
    final srv = c.selectedServer!;
    final bannerUrl = VoxConfig.resolveMediaUrl(srv.bannerUrl);
    final hasBanner = bannerUrl.isNotEmpty;

    return Container(
      height: hasBanner ? 84 : 52,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: VoxColors.graphiteBorder)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasBanner) ...[
            Image.network(
              bannerUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.45),
                    VoxColors.graphiteSidebar.withValues(alpha: 0.92),
                  ],
                ),
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Align(
              alignment: hasBanner ? Alignment.bottomCenter : Alignment.center,
              child: Padding(
                padding: EdgeInsets.only(bottom: hasBanner ? 8 : 0),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => showServerSettingsDialog(context, c),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                srv.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: VoxColors.blurpleTint,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'v${VoxConfig.appVersion}',
                                style: TextStyle(
                                  color: VoxColors.blurple,
                                  fontSize: 9,
                                  fontFamily: 'JetBrainsMono',
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (c.isStreamerModeActive) ...[
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: VoxColors.crimsonSoft,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'LIVE',
                                  style: TextStyle(
                                    color: VoxColors.crimson,
                                    fontSize: 8.5,
                                    fontFamily: 'JetBrainsMono',
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cargos & Inquisição',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.shield_outlined,
                          size: 17, color: VoxColors.textSecondary),
                      onPressed: () => showRolesModerationDialog(context, c),
                    ),
                    IconButton(
                      tooltip: 'Configurações do Santuário',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.tune_rounded,
                          size: 17, color: VoxColors.textSecondary),
                      onPressed: () => showServerSettingsDialog(context, c),
                    ),
                    if (canManageCh)
                      IconButton(
                        tooltip: 'Criar Câmara',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.add_rounded,
                            size: 18, color: VoxColors.ominiososGold),
                        onPressed: () => showCreateChannelDialog(context, c),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategorizedChannelsList(
    BuildContext context,
    AppController c,
    bool canManageCh,
    bool closeDrawerOnTap,
  ) {
    final grouped = c.channelsByCategory;

    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        ...grouped.entries.map((entry) {
          final catName = entry.key;
          final catChannels = entry.value;
          final collapsed = c.isCategoryCollapsed(catName);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(4),
                        onTap: () => c.toggleCategoryCollapsed(catName),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                collapsed
                                    ? Icons.chevron_right_rounded
                                    : Icons.expand_more_rounded,
                                size: 15,
                                color: VoxColors.textMuted,
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  catName.toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: VoxColors.textMuted,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                    fontFamily: 'JetBrainsMono',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (canManageCh)
                      InkWell(
                        borderRadius: BorderRadius.circular(4),
                        onTap: () => showCreateChannelDialog(
                          context,
                          c,
                          initialCategory: catName,
                        ),
                        child: const Padding(
                          padding: EdgeInsets.all(3),
                          child: Icon(Icons.add_rounded, size: 15, color: VoxColors.textMuted),
                        ),
                      ),
                  ],
                ),
              ),
              if (!collapsed)
                ...catChannels.map((ch) {
                  if (ch.type == ChannelType.text) {
                    final selected = !c.viewingVoiceStage && c.selectedChannel?.id == ch.id;
                    return _ChannelRow(
                      icon: Icons.tag_rounded,
                      label: ch.name,
                      selected: selected,
                      onEdit: canManageCh ? () => showEditChannelDialog(context, c, ch) : null,
                      onTap: () {
                        c.selectChannel(ch);
                        if (closeDrawerOnTap) Navigator.pop(context);
                      },
                    );
                  } else {
                    final active = c.activeVoiceChannel?.id == ch.id;
                    final viewingTextOnly =
                        !c.viewingVoiceStage && c.selectedChannel?.id == ch.id;
                    final hasError = active && c.voiceState == VoiceConnectionState.error;
                    final roomPeers = active
                        ? c.voiceParticipants
                        : (c.voiceRoomsByChannel[ch.id] ?? const []);
                    return Column(
                      children: [
                        _ChannelRow(
                          icon: hasError ? Icons.error_outline_rounded : Icons.volume_up_rounded,
                          label: ch.name,
                          selected: (active && c.viewingVoiceStage) || viewingTextOnly,
                          activeGreen: active && !hasError,
                          activeDanger: hasError,
                          chatBadgeCount: active && !c.voiceSideChatOpen ? c.voiceSideChatUnread : 0,
                          chatActive: (active && c.viewingVoiceStage && c.voiceSideChatOpen) ||
                              viewingTextOnly,
                          onOpenChat: () {
                            c.openVoiceChannelChat(ch);
                            if (closeDrawerOnTap) Navigator.pop(context);
                          },
                          onEdit: canManageCh ? () => showEditChannelDialog(context, c, ch) : null,
                          onTap: () {
                            c.selectChannel(ch);
                            if (closeDrawerOnTap) Navigator.pop(context);
                          },
                        ),
                        ...roomPeers.map((rawPeer) {
                          final p = c.resolveVoiceParticipant(rawPeer);
                          return InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => showPeerVolumeDialog(
                              context,
                              c,
                              p,
                              () => openVoiceParticipantProfile(context, c, p),
                            ),
                            child: Padding(
                              padding:
                                  const EdgeInsets.only(left: 28, right: 4, top: 3, bottom: 3),
                              child: Row(
                                children: [
                                  AvatarWithStatus(
                                    name: p.displayName,
                                    colorHex: p.avatarColor,
                                    photoUrl: p.photoUrl,
                                    avatarFrame: p.avatarFrame,
                                    size: 22,
                                    speaking: !hasError && p.speaking && !p.muted,
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      p.displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.speaking && !p.muted
                                            ? VoxColors.textPrimary
                                            : VoxColors.textSecondary,
                                        fontWeight: p.speaking && !p.muted
                                            ? FontWeight.w700
                                            : FontWeight.w400,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  if (p.screenSharing)
                                    Container(
                                      margin: const EdgeInsets.only(right: 4),
                                      padding:
                                          const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: VoxColors.crimson,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'AO VIVO',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 8,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  if (p.cameraOn)
                                    const Padding(
                                      padding: EdgeInsets.only(right: 4),
                                      child: Icon(Icons.videocam_rounded,
                                          size: 13, color: VoxColors.emerald),
                                    ),
                                  if (p.muted)
                                    const Icon(Icons.mic_off_rounded,
                                        size: 13, color: VoxColors.crimson),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    );
                  }
                }),
            ],
          );
        }),
      ],
    );
  }

  Widget _buildMainStage(BuildContext context) {
    final c = controller;
    if (c.viewingVoiceStage && c.activeVoiceChannel != null) {
      return VoiceStageView(controller: c, channel: c.activeVoiceChannel!);
    }
    if (c.activeSection == ActiveSection.dms) {
      if (c.viewingOverviewHub) {
        return OverviewHomeView(controller: c);
      }
      if (c.viewingFriendsHub || c.selectedDm == null) {
        return FriendsHubView(controller: c);
      }
      return ChatView(
        controller: c,
        title: c.selectedDm!.peer.displayName,
        subtitle: '@${c.selectedDm!.peer.handle} • ${c.selectedDm!.peer.status.labelPt}',
        isDm: true,
      );
    }
    if (c.selectedChannel != null) {
      return ChatView(
        controller: c,
        title: c.selectedChannel!.name,
        subtitle: c.selectedChannel!.topic,
      );
    }
    return OminiososTopographicBackdrop(
      lineOpacity: 0.055,
      showCornerRings: true,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const OminiososWordmark(stacked: true, fontSize: 22),
              const SizedBox(height: 18),
              Text('Bem-vindo ao Sussurros', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              const Text(
                'Funde seu primeiro Santuário secreto ou apresente um código de convite da Ominiosos.',
                textAlign: TextAlign.center,
                style: TextStyle(color: VoxColors.textSecondary),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => showCreateServerDialog(context, c),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Fundar Santuário'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showJoinInviteDialog(context, c),
                    icon: const Icon(Icons.vpn_key_outlined),
                    label: const Text('Apresentar Convite'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMembersRail(BuildContext context) {
    final c = controller;
    final onlineMembers =
        c.members.where((m) => m.status != PresenceStatus.offline).toList();
    final offlineMembers =
        c.members.where((m) => m.status == PresenceStatus.offline).toList();

    Widget buildMemberTile(ServerMember m, {required bool isOffline}) {
      final isMe = m.userId == c.currentUser?.id;
      final inVoiceRoom = c.voiceChannelWhereUserIs(m.userId);
      final subText = isOffline
          ? 'Offline'
          : [
              if (m.statusEmoji.trim().isNotEmpty) m.statusEmoji.trim(),
              if ((m.customStatus ?? '').trim().isNotEmpty)
                m.customStatus!.trim()
              else
                m.roleName,
            ].join(' ');

      return Opacity(
        opacity: isOffline ? 0.48 : 1.0,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => showUserProfileDialog(
            context,
            displayName: m.displayName,
            globalDisplayName: m.globalDisplayName,
            handle: m.handle,
            avatarColor: m.avatarColor,
            photoUrl: m.photoUrl,
            bannerColor: m.bannerColor,
            bannerUrl: m.bannerUrl,
            bannerStyle: m.bannerStyle,
            profileFlag: m.profileFlag,
            avatarFrame: m.avatarFrame,
            pronouns: m.pronouns,
            bio: m.bio,
            status: m.status,
            statusEmoji: m.statusEmoji,
            customStatus: m.customStatus,
            roleName: m.roleName,
            roleColor: m.roleColor,
            createdAt: m.joinedAt,
            trailingAction: isMe
                ? ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      showUserSettingsDialog(context, c);
                    },
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Personalizar Minha Ficha'),
                  )
                : buildProfileFriendshipActions(context, c, m.userId, m.handle),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(
              children: [
                AvatarWithStatus(
                  name: m.displayName,
                  colorHex: m.avatarColor,
                  photoUrl: m.photoUrl,
                  avatarFrame: m.avatarFrame,
                  size: 35,
                  status: m.status,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              m.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: isOffline
                                    ? VoxColors.textSecondary
                                    : VoxColors.fromHex(
                                        m.roleColor,
                                        fallback: VoxColors.textPrimary,
                                      ),
                              ),
                            ),
                          ),
                          if (m.profileFlag.isNotEmpty) ...[
                            const SizedBox(width: 5),
                            ProfileFlagBadge(flagId: m.profileFlag, width: 15, height: 10),
                          ],
                        ],
                      ),
                      if (inVoiceRoom != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(4),
                            onTap: () => c.selectChannel(inVoiceRoom),
                            child: Container(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: VoxColors.emeraldSoft,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: VoxColors.emerald.withValues(alpha: 0.5),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.volume_up_rounded,
                                      size: 11, color: VoxColors.emerald),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      inVoiceRoom.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: VoxColors.emerald,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      else
                        Text(
                          subText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10.5, color: VoxColors.textMuted),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: VoxColors.graphiteSidebar,
        border: Border(left: BorderSide(color: VoxColors.graphiteBorder)),
      ),
      padding: const EdgeInsets.all(12),
      child: ListView(
        children: [
          _SectionLabel('ONLINE • ${onlineMembers.length}'),
          const SizedBox(height: 4),
          ...onlineMembers.map((m) => buildMemberTile(m, isOffline: false)),
          if (offlineMembers.isNotEmpty) ...[
            const SizedBox(height: 14),
            _SectionLabel('OFFLINE • ${offlineMembers.length}'),
            const SizedBox(height: 4),
            ...offlineMembers.map((m) => buildMemberTile(m, isOffline: true)),
          ],
        ],
      ),
    );
  }
}

class _BadRollsFloatingCrestButton extends StatefulWidget {
  const _BadRollsFloatingCrestButton({
    required this.selected,
    required this.badgeCount,
    required this.onTap,
  });

  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  State<_BadRollsFloatingCrestButton> createState() =>
      _BadRollsFloatingCrestButtonState();
}

class _BadRollsFloatingCrestButtonState
    extends State<_BadRollsFloatingCrestButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.selected || _hovered;
    return Tooltip(
      message: 'Sussurros • Início e Resumo',
      waitDuration: const Duration(milliseconds: 220),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: 84,
            height: 60,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutQuart,
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: widget.selected
                        ? VoxColors.ominiososGold.withValues(alpha: 0.14)
                        : (_hovered
                            ? VoxColors.graphiteElevated
                            : VoxColors.graphiteSidebar),
                    borderRadius: BorderRadius.circular(active ? 15 : 18),
                    border: Border.all(
                      color: widget.selected
                          ? VoxColors.ominiososGold.withValues(alpha: 0.65)
                          : (_hovered
                              ? VoxColors.ominiososGold.withValues(alpha: 0.35)
                              : VoxColors.graphiteBorder),
                    ),
                    boxShadow: active
                        ? [
                            BoxShadow(
                              color: VoxColors.ominiososGold.withValues(
                                alpha: widget.selected ? 0.22 : 0.12,
                              ),
                              blurRadius: 16,
                            ),
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: const OminiososMonogram(height: 24, opacity: 1.0),
                ),
                if (widget.badgeCount > 0)
                  Positioned(
                    right: 12,
                    bottom: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: VoxColors.crimson,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: VoxColors.graphiteDeepest, width: 2),
                      ),
                      child: Text(
                        '${widget.badgeCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IncomingDmCallBanner extends StatelessWidget {
  const _IncomingDmCallBanner({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final call = controller.incomingDmCall;
    if (call == null) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        color: VoxColors.graphiteDeepest,
        border: Border(bottom: BorderSide(color: VoxColors.ominiososGold)),
      ),
      child: Row(
        children: [
          const Icon(Icons.ring_volume_rounded, color: VoxColors.ominiososGold, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${call.callerName} está invocando você para uma Chamada Direta de Voz',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: controller.dismissIncomingDmCall,
            child: const Text('Ignorar', style: TextStyle(color: VoxColors.textMuted)),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: VoxColors.emerald,
              foregroundColor: VoxColors.ominiososBlack,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            ),
            onPressed: controller.acceptIncomingDmCall,
            icon: const Icon(Icons.call_rounded, size: 16),
            label: const Text('Atender'),
          ),
        ],
      ),
    );
  }
}

class _UpdateReadyBanner extends StatelessWidget {
  const _UpdateReadyBanner({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final upd = controller.availableUpdate;
    if (upd == null) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: VoxColors.graphiteDeepest,
        border: Border(bottom: BorderSide(color: VoxColors.ominiososGold)),
      ),
      child: Row(
        children: [
          const Icon(Icons.system_update_alt_rounded, color: VoxColors.ominiososGold, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Nova edição Sussurros v${upd.version} liberada pela Ominiosos: ${upd.releaseNotes}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: VoxColors.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            ),
            onPressed: () => showUpdateAndShareDialog(
              context,
              controller,
              preloadedManifest: upd,
            ),
            icon: const Icon(Icons.download_rounded, size: 15),
            label: const Text('Atualizar', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _GlobalAlertBar extends StatelessWidget {
  const _GlobalAlertBar({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final alert = controller.activeAlert;
    if (alert == null) return const SizedBox.shrink();

    final isError = alert.severity == AlertSeverity.error;
    final accent = isError ? VoxColors.crimson : VoxColors.amber;
    final bg = isError ? const Color(0xFF2D1018) : const Color(0xFF2A210B);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: accent)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_rounded : Icons.warning_amber_rounded,
            color: accent,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.title,
                  style: const TextStyle(
                    color: VoxColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (alert.details != null && alert.details!.isNotEmpty)
                  Text(
                    alert.details!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: VoxColors.textSecondary, fontSize: 11),
                  ),
              ],
            ),
          ),
          if (alert.onRetry != null) ...[
            const SizedBox(width: 8),
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: accent.withValues(alpha: 0.35),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              onPressed: () => alert.onRetry!(),
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: Text(
                alert.retryLabel ?? 'Tentar novamente',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
          IconButton(
            tooltip: 'Fechar alerta',
            visualDensity: VisualDensity.compact,
            onPressed: controller.dismissAlert,
            icon: const Icon(Icons.close_rounded, size: 18, color: VoxColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _VoiceMiniBar extends StatelessWidget {
  const _VoiceMiniBar({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final diag = controller.voiceDiagnostics;
    final Color statusColor;
    final IconData statusIcon;
    final String statusLabel;

    switch (diag.state) {
      case VoiceConnectionState.connecting:
        statusColor = VoxColors.amber;
        statusIcon = Icons.sync_rounded;
        statusLabel = 'Abrindo Portal...';
        break;
      case VoiceConnectionState.warning:
        statusColor = VoxColors.amber;
        statusIcon = Icons.mic_off_rounded;
        statusLabel = 'Sem microfone';
        break;
      case VoiceConnectionState.error:
        statusColor = VoxColors.crimson;
        statusIcon = Icons.error_rounded;
        statusLabel = 'Falha na Voz';
        break;
      case VoiceConnectionState.connected:
        statusColor = VoxColors.emerald;
        statusIcon = Icons.wifi_calling_3_rounded;
        final ping = diag.pingMs != null ? ' • ${diag.pingMs} ms' : '';
        statusLabel = 'Voz Conectada$ping';
        break;
      case VoiceConnectionState.disconnected:
        statusColor = VoxColors.slate;
        statusIcon = Icons.volume_off_rounded;
        statusLabel = 'Desconectado';
        break;
    }

    return InkWell(
      onTap: controller.openVoiceStage,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: diag.state == VoiceConnectionState.error
              ? const Color(0xFF2B1016)
              : VoxColors.graphiteDeepest,
          border: Border(
            top: BorderSide(
              color: diag.state == VoiceConnectionState.error
                  ? VoxColors.crimson
                  : VoxColors.graphiteBorder,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(statusIcon, color: statusColor, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    statusLabel,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    controller.activeVoiceChannel!.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: VoxColors.textMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
            if (diag.state == VoiceConnectionState.error)
              IconButton(
                tooltip: 'Tentar reconectar',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.refresh_rounded, size: 18, color: VoxColors.amber),
                onPressed: controller.retryVoice,
              ),
            IconButton(
              tooltip: 'Encerrar chamada',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.call_end_rounded, size: 18, color: VoxColors.crimson),
              onPressed: controller.leaveVoice,
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Text(
        text,
        style: const TextStyle(
          color: VoxColors.textMuted,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          fontFamily: 'JetBrainsMono',
        ),
      ),
    );
  }
}

class _ChannelRow extends StatefulWidget {
  const _ChannelRow({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.onOpenChat,
    this.chatBadgeCount = 0,
    this.chatActive = false,
    this.onEdit,
    this.activeGreen = false,
    this.activeDanger = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onOpenChat;
  final int chatBadgeCount;
  final bool chatActive;
  final VoidCallback? onEdit;
  final bool activeGreen;
  final bool activeDanger;

  @override
  State<_ChannelRow> createState() => _ChannelRowState();
}

class _ChannelRowState extends State<_ChannelRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final showChatBtn = widget.onOpenChat != null &&
        (_hovered || widget.selected || widget.chatActive || widget.chatBadgeCount > 0);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onTap,
        onLongPress: widget.onEdit,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: widget.selected ? VoxColors.graphiteElevated : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: widget.selected
                ? Border.all(color: VoxColors.ominiososGold.withValues(alpha: 0.35))
                : null,
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 17,
                color: widget.activeDanger
                    ? VoxColors.crimson
                    : widget.activeGreen
                        ? VoxColors.emerald
                        : widget.selected
                            ? VoxColors.ominiososGold
                            : VoxColors.textMuted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                    color: widget.activeDanger
                        ? VoxColors.crimson
                        : widget.selected
                            ? VoxColors.textPrimary
                            : VoxColors.textSecondary,
                  ),
                ),
              ),
              if (showChatBtn)
                Tooltip(
                  message: 'Abrir bate-papo da call',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: widget.onOpenChat,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(
                            widget.chatActive
                                ? Icons.chat_bubble_rounded
                                : Icons.chat_bubble_outline_rounded,
                            size: 14.5,
                            color: widget.chatActive
                                ? VoxColors.ominiososGold
                                : VoxColors.textSecondary,
                          ),
                          if (widget.chatBadgeCount > 0)
                            Positioned(
                              right: -4,
                              top: -4,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: VoxColors.crimson,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (widget.onEdit != null && (_hovered || widget.selected))
                Tooltip(
                  message: 'Configurar câmara',
                  child: InkWell(
                    onTap: widget.onEdit,
                    child: const Padding(
                      padding: EdgeInsets.only(left: 4),
                      child: Icon(Icons.settings_outlined, size: 14, color: VoxColors.textMuted),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
