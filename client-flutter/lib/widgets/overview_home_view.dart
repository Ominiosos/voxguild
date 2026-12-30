import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../state/app_controller.dart';
import 'account_dialogs.dart';
import 'common_widgets.dart';
import 'dialogs.dart';

/// Smart Home Dashboard ("Início") shown when clicking the top-left Sussurros emblem:
/// summarizes notifications, where friends are online/in voice calls right now (1-click join),
/// active voice rooms across servers, and your communities.
class OverviewHomeView extends StatelessWidget {
  const OverviewHomeView({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final me = c.currentUser;
    final onlineFriends = c.onlineFriends;
    final pendingRequests = c.incomingFriendRequests;
    final activeRooms = c.activeVoiceRoomsAcrossServers;
    final hasUpdate = c.availableUpdate?.isNewerThanCurrent == true;
    final hasIncomingCall = c.incomingDmCall != null;
    final totalNotifications =
        pendingRequests.length + (hasIncomingCall ? 1 : 0) + (hasUpdate ? 1 : 0);

    return Container(
      color: VoxColors.graphiteChat,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Header Bar
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: VoxColors.graphiteChat,
              border: Border(bottom: BorderSide(color: VoxColors.graphiteBorder)),
            ),
            child: Row(
              children: [
                const Icon(Icons.explore_rounded, color: VoxColors.ominiososGold, size: 20),
                const SizedBox(width: 9),
                const Text(
                  'Início • Visão Geral',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                ),
                const Spacer(),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: VoxColors.textPrimary,
                    backgroundColor: VoxColors.graphiteElevated,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  ),
                  onPressed: () => c.openFriendsHub(FriendsTab.online),
                  icon: const Icon(Icons.people_alt_rounded, size: 16),
                  label: Text(
                    pendingRequests.isNotEmpty
                        ? 'Amigos (${pendingRequests.length})'
                        : 'Ver Amigos',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: VoxColors.ominiososGold,
                    foregroundColor: VoxColors.ominiososBlack,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  ),
                  onPressed: () => c.openFriendsHub(FriendsTab.add),
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 15),
                  label: const Text(
                    'Adicionar Amigo',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),

          // Scrollable Dashboard Body
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 28),
              children: [
                // Greeting & Live Summary Strip
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Olá, ${me?.displayName ?? 'Iniciado'}',
                            style: const TextStyle(
                              fontFamily: 'Raleway',
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: VoxColors.ominiososCream,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Aqui está o resumo ao vivo de onde seus amigos estão, salas ativas e notificações.',
                            style: const TextStyle(
                              color: VoxColors.textSecondary,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Quick Metric Summary Pills
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _SummaryStatChip(
                      icon: Icons.circle,
                      iconColor: VoxColors.emerald,
                      label: 'Amigos Online',
                      value: '${onlineFriends.length}',
                      onTap: () => c.openFriendsHub(FriendsTab.online),
                    ),
                    _SummaryStatChip(
                      icon: Icons.volume_up_rounded,
                      iconColor: VoxColors.emerald,
                      label: 'Calls Ativas Agora',
                      value: '${activeRooms.length}',
                    ),
                    _SummaryStatChip(
                      icon: Icons.notifications_active_outlined,
                      iconColor: totalNotifications > 0
                          ? VoxColors.ominiososGold
                          : VoxColors.textMuted,
                      label: 'Notificações',
                      value: '$totalNotifications',
                      onTap: pendingRequests.isNotEmpty
                          ? () => c.openFriendsHub(FriendsTab.pending)
                          : null,
                    ),
                    _SummaryStatChip(
                      icon: Icons.hub_outlined,
                      iconColor: VoxColors.textSecondary,
                      label: 'Comunidades',
                      value: '${c.servers.length}',
                    ),
                  ],
                ),

                // 1. NOTIFICATIONS SECTION (shown prominently whenever anything needs attention!)
                if (totalNotifications > 0) ...[
                  const SizedBox(height: 26),
                  const _OverviewSectionHeader(
                    icon: Icons.notifications_active_rounded,
                    iconColor: VoxColors.ominiososGold,
                    title: 'Notificações Pendentes',
                  ),
                  const SizedBox(height: 10),
                  if (hasIncomingCall && c.incomingDmCall != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: VoxColors.graphiteSidebar,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: VoxColors.emerald),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.ring_volume_rounded,
                              color: VoxColors.emerald, size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '${c.incomingDmCall!.callerName} está chamando você por voz agora!',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                          ),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: VoxColors.emerald,
                              foregroundColor: VoxColors.ominiososBlack,
                            ),
                            onPressed: c.acceptIncomingDmCall,
                            icon: const Icon(Icons.call_rounded, size: 15),
                            label: const Text('Atender'),
                          ),
                        ],
                      ),
                    ),
                  if (hasUpdate && c.availableUpdate != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: VoxColors.graphiteSidebar,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: VoxColors.ominiososGold.withValues(alpha: 0.55)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.system_update_alt_rounded,
                              color: VoxColors.ominiososGold, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Nova atualização v${c.availableUpdate!.version} pronta para instalar.',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                          ),
                          ElevatedButton(
                            onPressed: () => showUpdateAndShareDialog(
                              context,
                              c,
                              preloadedManifest: c.availableUpdate,
                            ),
                            child: const Text('Atualizar Agora'),
                          ),
                        ],
                      ),
                    ),
                  ...pendingRequests.map((req) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: VoxColors.graphiteSidebar,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: VoxColors.graphiteBorder),
                        ),
                        child: Row(
                          children: [
                            AvatarWithStatus(
                              name: req.user.displayName,
                              colorHex: req.user.avatarColor,
                              photoUrl: req.user.photoUrl,
                              avatarFrame: req.user.avatarFrame,
                              size: 38,
                              status: req.user.status,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${req.user.displayName} (@${req.user.handle})',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700, fontSize: 13.5),
                                  ),
                                  const Text(
                                    'Enviou um pedido de amizade para você',
                                    style: TextStyle(
                                        fontSize: 12, color: VoxColors.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: VoxColors.emerald,
                                foregroundColor: VoxColors.ominiososBlack,
                              ),
                              onPressed: () => c.acceptFriendRequest(req.id),
                              icon: const Icon(Icons.check_rounded, size: 15),
                              label: const Text('Aceitar'),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              tooltip: 'Recusar',
                              onPressed: () => c.removeOrDeclineFriendship(req.id),
                              icon: const Icon(Icons.close_rounded,
                                  size: 18, color: VoxColors.textMuted),
                            ),
                          ],
                        ),
                      )),
                ],

                // 2. LIVE VOICE ACTIVITY ("ATIVIDADES EM ALTA AGORA")
                const SizedBox(height: 26),
                const _OverviewSectionHeader(
                  icon: Icons.graphic_eq_rounded,
                  iconColor: VoxColors.emerald,
                  title: 'Em Alta Agora • Salas de Voz Ativas',
                ),
                const SizedBox(height: 10),
                if (activeRooms.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: VoxColors.graphiteSidebar,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: VoxColors.graphiteBorder),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.headphones_outlined,
                            color: VoxColors.textMuted, size: 20),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Nenhuma sala de voz ativa neste instante. Entre em qualquer canal de voz de uma comunidade para puxar conversa!',
                            style:
                                TextStyle(color: VoxColors.textSecondary, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: activeRooms.map((room) {
                      final isHere = c.activeVoiceChannel?.id == room.channel.id;
                      return Container(
                        width: 310,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: VoxColors.graphiteSidebar,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isHere
                                ? VoxColors.emerald
                                : VoxColors.emerald.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.volume_up_rounded,
                                    color: VoxColors.emerald, size: 17),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    room.channel.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'em ${room.server.name} • ${room.participants.length} na call',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: VoxColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: Wrap(
                                    spacing: 6,
                                    children: room.participants.take(5).map((p) {
                                      return Tooltip(
                                        message: p.displayName,
                                        child: AvatarWithStatus(
                                          name: p.displayName,
                                          colorHex: p.avatarColor,
                                          photoUrl: p.photoUrl,
                                          avatarFrame: p.avatarFrame,
                                          size: 28,
                                          speaking: p.speaking && !p.muted,
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: isHere
                                        ? VoxColors.graphiteElevated
                                        : VoxColors.emerald,
                                    foregroundColor: isHere
                                        ? VoxColors.emerald
                                        : VoxColors.ominiososBlack,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 7),
                                  ),
                                  onPressed: () =>
                                      c.jumpToServerVoiceChannel(room.server, room.channel),
                                  child: Text(
                                    isHere ? 'Ver Call' : 'Entrar Junto',
                                    style: const TextStyle(
                                        fontSize: 12, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),

                // 3. WHERE YOUR FRIENDS ARE RIGHT NOW ("ONDE SEUS AMIGOS ESTÃO")
                const SizedBox(height: 26),
                Row(
                  children: [
                    const Expanded(
                      child: _OverviewSectionHeader(
                        icon: Icons.radar_rounded,
                        iconColor: VoxColors.ominiososGold,
                        title: 'Onde Seus Amigos Estão Agora',
                      ),
                    ),
                    if (c.friends.isNotEmpty)
                      TextButton(
                        onPressed: () => c.openFriendsHub(FriendsTab.all),
                        child: Text('Ver todos (${c.friends.length})'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (onlineFriends.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: VoxColors.graphiteSidebar,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: VoxColors.graphiteBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.person_outline_rounded,
                            color: VoxColors.textMuted, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            c.friends.isEmpty
                                ? 'Você ainda não adicionou amigos. Adicione pelo @usuário para acompanhar quando estiverem online ou em call!'
                                : 'Nenhum amigo online agora (${c.friends.length} offline).',
                            style: const TextStyle(
                                color: VoxColors.textSecondary, fontSize: 13),
                          ),
                        ),
                        if (c.friends.isEmpty)
                          TextButton(
                            onPressed: () => c.openFriendsHub(FriendsTab.add),
                            child: const Text('Adicionar'),
                          ),
                      ],
                    ),
                  )
                else
                  ...onlineFriends.map((f) {
                    final voiceLoc = c.findVoiceLocationOfUser(f.user.id);
                    final statusText = voiceLoc != null
                        ? '🔊 Em call: ${voiceLoc.channel.name} (${voiceLoc.server.name})'
                        : ((f.user.customStatus ?? '').trim().isNotEmpty
                            ? '${f.user.statusEmoji} ${f.user.customStatus}'.trim()
                            : f.user.status.labelPt);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(
                        color: VoxColors.graphiteSidebar,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: VoxColors.graphiteBorder),
                      ),
                      child: Row(
                        children: [
                          AvatarWithStatus(
                            name: f.user.displayName,
                            colorHex: f.user.avatarColor,
                            photoUrl: f.user.photoUrl,
                            avatarFrame: f.user.avatarFrame,
                            size: 40,
                            status: f.user.status,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  f.user.displayName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  statusText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: voiceLoc != null
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: voiceLoc != null
                                        ? VoxColors.emerald
                                        : VoxColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (voiceLoc != null) ...[
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: VoxColors.emerald,
                                foregroundColor: VoxColors.ominiososBlack,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 11, vertical: 7),
                              ),
                              onPressed: () => c.jumpToServerVoiceChannel(
                                  voiceLoc.server, voiceLoc.channel),
                              icon: const Icon(Icons.headset_mic_rounded, size: 15),
                              label: const Text(
                                'Entrar na Call',
                                style: TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w800),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          OutlinedButton.icon(
                            onPressed: () => c.startDmWith(f.user.id),
                            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 15),
                            label: const Text('Mensagem', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    );
                  }),

                // 4. COMMUNITIES / SERVERS SECTION
                const SizedBox(height: 26),
                Row(
                  children: [
                    const Expanded(
                      child: _OverviewSectionHeader(
                        icon: Icons.workspaces_rounded,
                        iconColor: VoxColors.textPrimary,
                        title: 'Suas Comunidades',
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => showJoinInviteDialog(context, c),
                      icon: const Icon(Icons.vpn_key_outlined, size: 15),
                      label: const Text('Usar Código'),
                    ),
                    const SizedBox(width: 4),
                    TextButton.icon(
                      onPressed: () => showCreateServerDialog(context, c),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Criar Servidor'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: c.servers.map((srv) {
                    final activeCount = c.activeVoiceUserCountInServer(srv.id);
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => c.selectServer(srv),
                      child: Container(
                        width: 260,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: VoxColors.graphiteSidebar,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: VoxColors.graphiteBorder),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: VoxColors.fromHex(srv.accentColor),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                srv.iconInitials,
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13.5,
                                  color: VoxColors.foregroundOn(
                                      VoxColors.fromHex(srv.accentColor)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    srv.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800, fontSize: 13.8),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    activeCount > 0
                                        ? '🔊 $activeCount em voz • ${srv.memberCount} membros'
                                        : '${srv.memberCount} membro${srv.memberCount == 1 ? '' : 's'}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: activeCount > 0
                                          ? VoxColors.emerald
                                          : VoxColors.textMuted,
                                      fontWeight: activeCount > 0
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded,
                                color: VoxColors.textMuted, size: 18),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewSectionHeader extends StatelessWidget {
  const _OverviewSectionHeader({
    required this.icon,
    required this.iconColor,
    required this.title,
  });

  final IconData icon;
  final Color iconColor;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            color: VoxColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _SummaryStatChip extends StatelessWidget {
  const _SummaryStatChip({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: VoxColors.graphiteSidebar,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: VoxColors.graphiteBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: iconColor),
            const SizedBox(width: 8),
            Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                fontFamily: 'JetBrainsMono',
                color: VoxColors.textPrimary,
              ),
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: VoxColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
