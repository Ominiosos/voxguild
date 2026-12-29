import 'package:flutter/material.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/voice_service.dart';
import '../state/app_controller.dart';
import 'chat_view.dart';
import 'common_widgets.dart';
import 'dialogs.dart';
import 'account_dialogs.dart';
import 'audio_settings_dialog.dart';
import 'friends_view.dart';
import 'nettest_dialog.dart';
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
                ? (controller.viewingFriendsHub
                    ? 'Amigos'
                    : (controller.selectedDm?.peer.displayName ?? 'Mensagens Diretas'))
                : (controller.selectedServer?.name ?? 'VoxGuild'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          actions: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                IconButton(
                  tooltip: 'Amigos',
                  icon: Icon(
                    Icons.people_alt_rounded,
                    color: controller.activeSection == ActiveSection.dms &&
                            controller.viewingFriendsHub
                        ? VoxColors.emerald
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
                  tooltip: 'Membros do Servidor',
                  icon: const Icon(Icons.group_outlined),
                  onPressed: () => Scaffold.of(innerCtx).openEndDrawer(),
                ),
              ),
              IconButton(
                tooltip: 'Cargos & Convite',
                icon: const Icon(Icons.shield_outlined),
                onPressed: () => showRolesModerationDialog(context, controller),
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
          width: 320,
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
      body: Row(
        children: [
          serverRail,
          SizedBox(width: 248, child: sidebar),
          Expanded(child: mainStage),
          if (showMembersRail) SizedBox(width: 228, child: _buildMembersRail(context)),
        ],
      ),
    );
  }

  Widget _buildServerRail(BuildContext context) {
    final c = controller;
    return Container(
      width: 68,
      color: VoxColors.graphiteDeepest,
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              ServerRailTile(
                label: 'DM',
                tooltip: 'Amigos e Mensagens Diretas',
                icon: Icons.people_alt_rounded,
                selected: c.activeSection == ActiveSection.dms,
                onTap: c.openDmSection,
              ),
              if (c.pendingFriendsCount > 0)
                Positioned(
                  right: 4,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: VoxColors.crimson,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: VoxColors.graphiteDeepest, width: 2),
                    ),
                    child: Text(
                      '${c.pendingFriendsCount}',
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: Divider(height: 1, color: VoxColors.graphiteBorder),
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
                  selected: c.activeSection == ActiveSection.server && c.selectedServer?.id == s.id,
                  onTap: () => c.selectServer(s),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          ServerRailTile(
            label: '+',
            tooltip: 'Criar servidor',
            icon: Icons.add_rounded,
            selected: false,
            colorHex: '#23A55A',
            onTap: () => showCreateServerDialog(context, c),
          ),
          const SizedBox(height: 6),
          ServerRailTile(
            label: 'IN',
            tooltip: 'Entrar por convite',
            icon: Icons.explore_rounded,
            selected: false,
            onTap: () => showJoinInviteDialog(context, c),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar(BuildContext context, {bool closeDrawerOnTap = false}) {
    final c = controller;
    final me = c.currentUser;

    return Container(
      color: VoxColors.graphiteSidebar,
      child: Column(
        children: [
          // Header
          if (c.activeSection == ActiveSection.server && c.selectedServer != null)
            Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: VoxColors.graphiteDeepest)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            c.selectedServer!.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 6),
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
                  IconButton(
                    tooltip: 'Cargos & Convite',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.shield_outlined, size: 18, color: VoxColors.textSecondary),
                    onPressed: () => showRolesModerationDialog(context, c),
                  ),
                  if (c.myMembership?.canManageChannels == true)
                    IconButton(
                      tooltip: 'Criar canal',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.add_rounded, size: 18, color: VoxColors.textSecondary),
                      onPressed: () => showCreateChannelDialog(context, c),
                    ),
                ],
              ),
            )
          else
            Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: VoxColors.graphiteDeepest)),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Mensagens Diretas',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                  IconButton(
                    tooltip: 'Nova DM',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add_comment_outlined,
                        size: 18, color: VoxColors.textSecondary),
                    onPressed: () => showNewDmDialog(context, c),
                  ),
                ],
              ),
            ),

          // Body
          Expanded(
            child: c.activeSection == ActiveSection.dms
                ? ListView(
                    padding: const EdgeInsets.all(8),
                    children: [
                      ListTile(
                        dense: true,
                        selected: c.viewingFriendsHub,
                        selectedTileColor: VoxColors.graphiteElevated,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        leading: const Icon(Icons.people_alt_rounded, size: 20),
                        title: const Text(
                          'Amigos',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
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
                      const SizedBox(height: 8),
                      const _SectionLabel('MENSAGENS DIRETAS'),
                      ...c.dmThreads.map((t) {
                        final selected = !c.viewingFriendsHub && c.selectedDm?.id == t.id;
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
                          title: Text(t.peer.displayName,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          subtitle: t.lastMessagePreview.isNotEmpty
                              ? Text(t.lastMessagePreview,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      const TextStyle(fontSize: 11, color: VoxColors.textMuted))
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
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'Crie ou entre em um servidor na barra à esquerda.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: VoxColors.textMuted, fontSize: 12),
                          ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(8),
                        children: [
                          const _SectionLabel('CANAIS DE TEXTO'),
                          ...c.textChannels.map((ch) {
                            final selected = !c.viewingVoiceStage && c.selectedChannel?.id == ch.id;
                            return _ChannelRow(
                              icon: Icons.tag_rounded,
                              label: ch.name,
                              selected: selected,
                              onTap: () {
                                c.selectChannel(ch);
                                if (closeDrawerOnTap) Navigator.pop(context);
                              },
                            );
                          }),
                          const SizedBox(height: 12),
                          const _SectionLabel('CANAIS DE VOZ'),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () {
                                if (closeDrawerOnTap) Navigator.pop(context);
                                showNetworkBotTestDialog(context, c);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: VoxColors.emeraldSoft,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: VoxColors.emerald.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.smart_toy_outlined,
                                        size: 17, color: VoxColors.emerald),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Testar Internet & Voz (Robôs)',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: VoxColors.emerald,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          ...c.voiceChannels.map((ch) {
                            final active = c.activeVoiceChannel?.id == ch.id;
                            final hasError = active && c.voiceState == VoiceConnectionState.error;
                            final roomPeers = active
                                ? c.voiceParticipants
                                : (c.voiceRoomsByChannel[ch.id] ?? const []);
                            return Column(
                              children: [
                                _ChannelRow(
                                  icon: hasError
                                      ? Icons.error_outline_rounded
                                      : Icons.volume_up_rounded,
                                  label: ch.name,
                                  selected: active && c.viewingVoiceStage,
                                  activeGreen: active && !hasError,
                                  activeDanger: hasError,
                                  onTap: () {
                                    c.selectChannel(ch);
                                    if (closeDrawerOnTap) Navigator.pop(context);
                                  },
                                ),
                                ...roomPeers.map(
                                  (rawPeer) {
                                    final p = c.resolveVoiceParticipant(rawPeer);
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(6),
                                      onTap: () => openVoiceParticipantProfile(context, c, p),
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                            left: 28, right: 4, top: 3, bottom: 3),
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
                                                      ? FontWeight.w600
                                                      : FontWeight.w400,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                            if (p.screenSharing)
                                              Container(
                                                margin: const EdgeInsets.only(right: 4),
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 5, vertical: 1),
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
                                  },
                                ),
                              ],
                            );
                          }),
                        ],
                      ),
          ),

          // Active Voice Mini-bar with real connection state color
          if (c.activeVoiceChannel != null) _VoiceMiniBar(controller: c),

          // Bottom User Profile Bar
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
                                    style:
                                        const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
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
                    tooltip: 'Testar Conexão & Sala com Robôs (5s)',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.network_check_rounded,
                        size: 18, color: VoxColors.emerald),
                    onPressed: () => showNetworkBotTestDialog(context, c),
                  ),
                  IconButton(
                    tooltip: 'Configurar Microfone & Áudio',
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

  Widget _buildMainStage(BuildContext context) {
    final c = controller;
    if (c.viewingVoiceStage &&
        c.activeVoiceChannel != null &&
        c.activeSection == ActiveSection.server) {
      return VoiceStageView(controller: c, channel: c.activeVoiceChannel!);
    }
    if (c.activeSection == ActiveSection.dms) {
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
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.asset('assets/images/voxguild_logo.jpg', width: 72, height: 72),
          ),
          const SizedBox(height: 16),
          Text('Bem-vindo ao VoxGuild', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          const Text('Crie seu primeiro servidor ou entre com um código de convite.',
              style: TextStyle(color: VoxColors.textSecondary)),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            children: [
              ElevatedButton.icon(
                onPressed: () => showCreateServerDialog(context, c),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Criar servidor'),
              ),
              OutlinedButton.icon(
                onPressed: () => showJoinInviteDialog(context, c),
                icon: const Icon(Icons.login_rounded),
                label: const Text('Usar convite'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMembersRail(BuildContext context) {
    final c = controller;
    return Container(
      color: VoxColors.graphiteSidebar,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('MEMBROS — ${c.members.length}'),
          const SizedBox(height: 6),
          Expanded(
            child: ListView.builder(
              itemCount: c.members.length,
              itemBuilder: (_, idx) {
                final m = c.members[idx];
                final isMe = m.userId == c.currentUser?.id;
                final subText = [
                  if (m.statusEmoji.trim().isNotEmpty) m.statusEmoji.trim(),
                  if ((m.customStatus ?? '').trim().isNotEmpty)
                    m.customStatus!.trim()
                  else
                    m.roleName,
                ].join(' ');

                return InkWell(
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
                            label: const Text('Personalizar Meu Perfil'),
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
                          size: 34,
                          status: m.status,
                        ),
                        const SizedBox(width: 8),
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
                                        fontWeight: FontWeight.w600,
                                        color: VoxColors.fromHex(m.roleColor,
                                            fallback: VoxColors.textPrimary),
                                      ),
                                    ),
                                  ),
                                  if (m.profileFlag.isNotEmpty) ...[
                                    const SizedBox(width: 5),
                                    ProfileFlagBadge(flagId: m.profileFlag, width: 15, height: 10),
                                  ],
                                ],
                              ),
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
                );
              },
            ),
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
      decoration: const BoxDecoration(
        color: Color(0xFF1A3628),
        border: Border(bottom: BorderSide(color: VoxColors.emerald, width: 1.2)),
      ),
      child: Row(
        children: [
          const Icon(Icons.system_update_alt_rounded, color: VoxColors.emerald, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Nova atualização v${upd.version} disponível! ${upd.releaseNotes}',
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
              backgroundColor: VoxColors.emerald,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            ),
            onPressed: () => showUpdateAndShareDialog(
              context,
              controller,
              preloadedManifest: upd,
            ),
            icon: const Icon(Icons.download_rounded, size: 15),
            label: const Text('Baixar e Atualizar', style: TextStyle(fontSize: 12)),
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
    final bg = isError ? const Color(0xFF3E1C22) : const Color(0xFF3A2F19);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: accent, width: 1.5)),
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
              label: Text(alert.retryLabel ?? 'Tentar novamente',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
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
        statusLabel = 'Conectando...';
        break;
      case VoiceConnectionState.warning:
        statusColor = VoxColors.amber;
        statusIcon = Icons.mic_off_rounded;
        statusLabel = 'Sem microfone';
        break;
      case VoiceConnectionState.error:
        statusColor = VoxColors.crimson;
        statusIcon = Icons.error_rounded;
        statusLabel = 'Erro na Voz';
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
              ? const Color(0xFF331B20)
              : const Color(0xFF232428),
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
              tooltip: 'Desconectar voz',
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
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          fontFamily: 'JetBrainsMono',
        ),
      ),
    );
  }
}

class _ChannelRow extends StatelessWidget {
  const _ChannelRow({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.activeGreen = false,
    this.activeDanger = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool activeGreen;
  final bool activeDanger;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? VoxColors.graphiteElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: activeDanger
                  ? VoxColors.crimson
                  : activeGreen
                      ? VoxColors.emerald
                      : selected
                          ? VoxColors.textPrimary
                          : VoxColors.textMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: activeDanger
                      ? VoxColors.crimson
                      : selected
                          ? VoxColors.textPrimary
                          : VoxColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
