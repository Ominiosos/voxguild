import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../state/app_controller.dart';
import 'account_dialogs.dart';
import 'audio_settings_dialog.dart';
import 'common_widgets.dart';
import 'user_settings_dialog.dart';

Future<void> showCreateServerDialog(BuildContext context, AppController c) async {
  final nameCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  String colorHex = VoxColors.rolePalette.first;

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Criar servidor'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Nome do servidor'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(labelText: 'Descrição (opcional)'),
              ),
              const SizedBox(height: 14),
              const Text('Cor de destaque', style: TextStyle(fontSize: 12, color: VoxColors.textSecondary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: VoxColors.rolePalette.map((hex) {
                  return InkWell(
                    onTap: () => setState(() => colorHex = hex),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: VoxColors.fromHex(hex),
                        shape: BoxShape.circle,
                        border: hex == colorHex ? Border.all(color: Colors.white, width: 2.5) : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().length < 2) return;
              await c.createServer(
                name: nameCtrl.text.trim(),
                description: descCtrl.text.trim(),
                accentColor: colorHex,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Criar'),
          ),
        ],
      ),
    ),
  );
}

Future<void> showJoinInviteDialog(BuildContext context, AppController c) async {
  final codeCtrl = TextEditingController();
  String? error;

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Entrar com código de convite'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Código de convite',
                  hintText: 'Ex.: VOXHQ1',
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: VoxColors.crimson, fontSize: 12)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              try {
                await c.joinServerByInvite(codeCtrl.text);
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                setState(() => error = e.toString());
              }
            },
            child: const Text('Entrar'),
          ),
        ],
      ),
    ),
  );
}

Future<void> showCreateChannelDialog(
  BuildContext context,
  AppController c, {
  String? initialCategory,
}) async {
  final nameCtrl = TextEditingController();
  final topicCtrl = TextEditingController();
  final catCtrl = TextEditingController(text: initialCategory ?? '');
  ChannelType type = ChannelType.text;

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Nova Câmara do Santuário'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<ChannelType>(
                segments: const [
                  ButtonSegment(
                      value: ChannelType.text, icon: Icon(Icons.tag), label: Text('Texto')),
                  ButtonSegment(
                      value: ChannelType.voice,
                      icon: Icon(Icons.volume_up),
                      label: Text('Ritual de Voz')),
                ],
                selected: {type},
                onSelectionChanged: (s) => setState(() => type = s.first),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nome da câmara',
                  hintText: 'Ex.: mesa-vampiro ou cripta-geral',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: catCtrl,
                decoration: InputDecoration(
                  labelText: 'Categoria (opcional)',
                  hintText: type == ChannelType.voice ? 'RITUAIS DE VOZ' : 'CÂMARAS DE TEXTO',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: topicCtrl,
                decoration: const InputDecoration(labelText: 'Tópico (opcional)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              await c.createChannel(
                name: nameCtrl.text.trim(),
                type: type,
                topic: topicCtrl.text.trim(),
                category: catCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Criar Câmara'),
          ),
        ],
      ),
    ),
  );
}

Future<void> showRolesModerationDialog(BuildContext context, AppController c) async {
  final roleNameCtrl = TextEditingController();
  String roleColor = VoxColors.rolePalette[1];
  bool manageCh = false;
  bool manageRoles = false;
  bool modMsgs = true;
  bool kick = false;

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text('Cargos & Moderação — ${c.selectedServer?.name ?? ''}'),
        content: SizedBox(
          width: 480,
          height: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (c.selectedServer != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: VoxColors.graphiteDeepest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Text('Convite: ', style: TextStyle(color: VoxColors.textMuted)),
                        Text(
                          c.isStreamerModeActive
                              ? '•••••• (Modo Streamer)'
                              : c.selectedServer!.inviteCode,
                          style: const TextStyle(
                            color: VoxColors.textPrimary,
                            fontFamily: 'JetBrainsMono',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: c.selectedServer!.inviteCode));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Código de convite copiado!')),
                            );
                          },
                          icon: const Icon(Icons.copy, size: 15),
                          label: const Text('Copiar'),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                const Text('Cargos atuais', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: c.roles.map((r) => RoleBadge(name: r.name, colorHex: r.colorHex)).toList(),
                ),
                const Divider(height: 24),
                const Text('Criar cargo personalizado', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                TextField(
                  controller: roleNameCtrl,
                  decoration: const InputDecoration(labelText: 'Nome do cargo'),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: VoxColors.rolePalette.map((hex) {
                    return InkWell(
                      onTap: () => setState(() => roleColor = hex),
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: VoxColors.fromHex(hex),
                          shape: BoxShape.circle,
                          border: hex == roleColor ? Border.all(color: Colors.white, width: 2) : null,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: manageCh,
                  title: const Text('Gerenciar canais'),
                  onChanged: (v) => setState(() => manageCh = v ?? false),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: manageRoles,
                  title: const Text('Gerenciar cargos'),
                  onChanged: (v) => setState(() => manageRoles = v ?? false),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: modMsgs,
                  title: const Text('Moderar mensagens'),
                  onChanged: (v) => setState(() => modMsgs = v ?? false),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: kick,
                  title: const Text('Expulsar membros'),
                  onChanged: (v) => setState(() => kick = v ?? false),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton(
                    onPressed: () async {
                      if (roleNameCtrl.text.trim().isEmpty) return;
                      await c.createRole(
                        name: roleNameCtrl.text.trim(),
                        colorHex: roleColor,
                        canManageChannels: manageCh,
                        canManageRoles: manageRoles,
                        canModerateMessages: modMsgs,
                        canKickMembers: kick,
                      );
                      roleNameCtrl.clear();
                      setState(() {});
                    },
                    child: const Text('Adicionar cargo'),
                  ),
                ),
                const Divider(height: 24),
                const Text('Membros', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                ...c.members.map(
                  (m) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: AvatarWithStatus(
                      name: m.displayName,
                      colorHex: m.avatarColor,
                      photoUrl: m.photoUrl,
                      avatarFrame: m.avatarFrame,
                      size: 32,
                      status: m.status,
                    ),
                    title: Text(m.displayName),
                    subtitle: Text('@${m.handle} • ${m.roleName}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (c.myMembership?.canManageRoles == true && !m.isOwner)
                          DropdownButton<String>(
                            value: c.roles.any((r) => r.id == m.roleId) ? m.roleId : null,
                            underline: const SizedBox.shrink(),
                            items: c.roles
                                .map((r) => DropdownMenuItem(value: r.id, child: Text(r.name)))
                                .toList(),
                            onChanged: (roleId) async {
                              if (roleId == null) return;
                              await c.assignMemberRole(m.userId, roleId);
                              setState(() {});
                            },
                          ),
                        if (c.myMembership?.canKickMembers == true &&
                            !m.isOwner &&
                            m.userId != c.currentUser?.id)
                          IconButton(
                            tooltip: 'Expulsar membro',
                            icon: const Icon(Icons.person_remove_rounded,
                                size: 18, color: VoxColors.crimson),
                            onPressed: () async {
                              await c.kickMember(m.userId);
                              setState(() {});
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
      ),
    ),
  );
}

Future<void> showProfileDialog(BuildContext context, AppController c) async {
  await showUserSettingsDialog(context, c);
}

Future<void> showNewDmDialog(BuildContext context, AppController c) async {
  final searchCtrl = TextEditingController();
  List<UserProfile> results = [];

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Nova mensagem direta'),
        content: SizedBox(
          width: 360,
          height: 300,
          child: Column(
            children: [
              TextField(
                controller: searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Buscar por @handle ou nome...',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: () async {
                      final list = await c.api.searchUsers(searchCtrl.text);
                      setState(() => results = list);
                    },
                  ),
                ),
                onSubmitted: (q) async {
                  final list = await c.api.searchUsers(q);
                  setState(() => results = list);
                },
              ),
              const SizedBox(height: 10),
              Expanded(
                child: results.isEmpty
                    ? const Center(
                        child: Text('Busque um membro para iniciar uma DM.',
                            style: TextStyle(color: VoxColors.textMuted, fontSize: 12)),
                      )
                    : ListView.builder(
                        itemCount: results.length,
                        itemBuilder: (_, idx) {
                          final u = results[idx];
                          return ListTile(
                            leading: AvatarWithStatus(
                              name: u.displayName,
                              colorHex: u.avatarColor,
                              photoUrl: u.photoUrl,
                              avatarFrame: u.avatarFrame,
                              size: 34,
                              status: u.status,
                            ),
                            title: Text(u.displayName),
                            subtitle: Text('@${u.handle}'),
                            onTap: () async {
                              Navigator.pop(ctx);
                              await c.startDmWith(u.id);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
      ),
    ),
  );
}
