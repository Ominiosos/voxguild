import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../core/config.dart';
import '../core/gif_studio.dart';
import '../core/preferences.dart';
import '../core/security.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/sound_effects.dart';
import '../services/voice_service.dart';
import '../state/app_controller.dart';
import 'account_dialogs.dart';
import 'common_widgets.dart';
import 'emoji_gif_studio.dart';
import 'nettest_dialog.dart';

enum SettingsGroup {
  user('CONFIGURAÇÕES DE USUÁRIO'),
  app('CONFIGURAÇÕES DO APP');

  const SettingsGroup(this.heading);
  final String heading;
}

enum SettingsTab {
  account(
    SettingsGroup.user,
    Icons.person_outline_rounded,
    'Minha Conta',
    'conta email senha seguranca dpapi handle usuario status',
  ),
  profile(
    SettingsGroup.user,
    Icons.badge_outlined,
    'Perfis',
    'perfil avatar foto gif banner faixa bandeira pronomes bio apelido servidor moldura decoracao',
  ),
  privacyAndChat(
    SettingsGroup.user,
    Icons.shield_outlined,
    'Conteúdo e Social',
    'privacidade dm mensagens diretas social filtro midia',
  ),
  appearance(
    SettingsGroup.app,
    Icons.palette_outlined,
    'Aparência',
    'aparencia tema escuro cor destaque compacto confortavel chat',
  ),
  accessibility(
    SettingsGroup.app,
    Icons.accessibility_new_rounded,
    'Acessibilidade',
    'acessibilidade fonte tamanho movimento reduzido animacao horario 24h',
  ),
  voiceAndSound(
    SettingsGroup.app,
    Icons.mic_none_rounded,
    'Voz e Vídeo',
    'voz video microfone fone audio camera tela ptt sensibilidade ruido eco robo teste',
  ),
  emojisAndGifs(
    SettingsGroup.app,
    Icons.emoji_emotions_outlined,
    'Bate-papo e Emojis',
    'chat bate-papo emojis figurinhas gifs estudio reacoes enter imagens',
  ),
  notifications(
    SettingsGroup.app,
    Icons.notifications_none_rounded,
    'Notificações e Sons',
    'notificacoes sons efeitos volume alerta chamada mensagem mute',
  ),
  streamerMode(
    SettingsGroup.app,
    Icons.videocam_outlined,
    'Modo Streamer',
    'streamer live transmissao ocultar email convite ip tela',
  ),
  serverAndUpdates(
    SettingsGroup.app,
    Icons.dns_outlined,
    'Avançado e Servidor',
    'avancado servidor host url ip atualizacao versao download amigo primo radmin',
  );

  const SettingsTab(this.group, this.icon, this.label, this.keywords);
  final SettingsGroup group;
  final IconData icon;
  final String label;
  final String keywords;
}

Future<void> showUserSettingsDialog(
  BuildContext context,
  AppController controller, {
  SettingsTab initialTab = SettingsTab.profile,
}) async {
  await showGeneralDialog(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Configurações de Usuário',
    barrierColor: Colors.black.withValues(alpha: 0.82),
    transitionDuration: controller.userPrefs.reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 190),
    pageBuilder: (ctx, _, __) => _UserSettingsWorkspace(
      controller: controller,
      initialTab: initialTab,
    ),
    transitionBuilder: (ctx, anim, _, child) {
      if (controller.userPrefs.reducedMotion) return child;
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutQuart);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 1.05, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Authentic Discord bottom-left user bar popout card with quick status picker,
/// thought-bubble status editor, profile editor launcher, and account switcher.
Future<void> showQuickUserPopover(BuildContext context, AppController controller) async {
  final me = controller.currentUser;
  if (me == null) return;

  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Menu rápido de perfil',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: controller.userPrefs.reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 160),
    pageBuilder: (ctx, _, __) => _QuickDiscordUserPopout(controller: controller),
    transitionBuilder: (ctx, anim, _, child) {
      if (controller.userPrefs.reducedMotion) return child;
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          alignment: Alignment.bottomLeft,
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _QuickDiscordUserPopout extends StatefulWidget {
  const _QuickDiscordUserPopout({required this.controller});
  final AppController controller;

  @override
  State<_QuickDiscordUserPopout> createState() => _QuickDiscordUserPopoutState();
}

class _QuickDiscordUserPopoutState extends State<_QuickDiscordUserPopout> {
  bool _editingStatus = false;
  bool _showingStatuses = false;
  late TextEditingController _quickStatusCtrl;
  late String _quickEmoji;

  @override
  void initState() {
    super.initState();
    final me = widget.controller.currentUser;
    _quickStatusCtrl = TextEditingController(text: me?.customStatus ?? '');
    _quickEmoji = me?.statusEmoji ?? '';
  }

  @override
  void dispose() {
    _quickStatusCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context).size;
    final isDesktop = screen.width >= 920;

    final cardContent = ListenableBuilder(
      listenable: widget.controller,
      builder: (ctx, _) {
        final user = widget.controller.currentUser;
        if (user == null) return const SizedBox.shrink();
        final myMem = widget.controller.myMembership;
        final effectiveName =
            (myMem?.nickname != null && myMem!.nickname!.trim().isNotEmpty)
                ? myMem.nickname!
                : user.displayName;

        return Material(
          color: Colors.transparent,
          child: Container(
            width: 332,
            decoration: BoxDecoration(
              color: const Color(0xFF111214),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.6),
                  blurRadius: 32,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                UserProfileCard(
                  width: 332,
                  displayName: effectiveName,
                  globalDisplayName: user.displayName,
                  serverNameBadge: widget.controller.selectedServer?.name,
                  handle: user.handle,
                  avatarColor: user.avatarColor,
                  photoUrl: myMem?.serverAvatarUrl ?? user.photoUrl,
                  bannerColor: user.bannerColor,
                  bannerUrl: myMem?.serverBannerUrl ?? user.bannerUrl,
                  bannerStyle: user.bannerStyle,
                  profileFlag: user.profileFlag,
                  avatarFrame: user.avatarFrame,
                  pronouns: user.pronouns,
                  bio: user.bio,
                  status: user.status,
                  statusEmoji: user.statusEmoji,
                  customStatus: user.customStatus,
                  roleName: myMem?.roleName,
                  roleColor: myMem?.roleColor,
                  createdAt: user.createdAt,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E1F22),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _PopoutMenuRow(
                          icon: Icons.edit_rounded,
                          label: 'Editar Perfil',
                          onTap: () {
                            Navigator.pop(context);
                            showUserSettingsDialog(
                              context,
                              widget.controller,
                              initialTab: SettingsTab.profile,
                            );
                          },
                        ),
                        const Divider(height: 8, color: Color(0xFF2B2D31)),
                        _PopoutMenuRow(
                          leading: DiscordStatusBadge(
                            status: user.status,
                            size: 11,
                            borderWidth: 0,
                            cutoutColor: const Color(0xFF1E1F22),
                          ),
                          label: user.status.labelPt,
                          trailing: Icon(
                            _showingStatuses
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.chevron_right_rounded,
                            size: 18,
                            color: VoxColors.textMuted,
                          ),
                          onTap: () => setState(() => _showingStatuses = !_showingStatuses),
                        ),
                        if (_showingStatuses)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                            child: Column(
                              children: PresenceStatus.values.map((s) {
                                final selected = user.status == s;
                                return InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () {
                                    widget.controller.updateProfile(status: s);
                                    setState(() => _showingStatuses = false);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? VoxColors.blurple.withValues(alpha: 0.16)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      children: [
                                        DiscordStatusBadge(
                                          status: s,
                                          size: 11,
                                          borderWidth: 0,
                                          cutoutColor: const Color(0xFF1E1F22),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            s.labelPt,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight:
                                                  selected ? FontWeight.w700 : FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        if (selected)
                                          Icon(Icons.check_rounded,
                                              size: 15, color: VoxColors.blurple),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        _PopoutMenuRow(
                          icon: Icons.sentiment_satisfied_alt_rounded,
                          label: (user.customStatus?.isNotEmpty ?? false)
                              ? 'Editar status personalizado'
                              : 'Definir status personalizado',
                          trailing: (user.customStatus?.isNotEmpty ?? false) ||
                                  user.statusEmoji.isNotEmpty
                              ? IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Limpar status',
                                  onPressed: () {
                                    _quickStatusCtrl.clear();
                                    _quickEmoji = '';
                                    widget.controller.updateProfile(
                                      statusEmoji: '',
                                      customStatus: '',
                                    );
                                  },
                                  icon: const Icon(Icons.cancel_rounded,
                                      size: 16, color: VoxColors.textMuted),
                                )
                              : null,
                          onTap: () => setState(() => _editingStatus = !_editingStatus),
                        ),
                        if (_editingStatus)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    InkWell(
                                      onTap: () {
                                        const cycle = ['🎮', '💻', '🎧', '🔥', '☕', '🚀', '✨', ''];
                                        final idx = cycle.indexOf(_quickEmoji);
                                        setState(() =>
                                            _quickEmoji = cycle[(idx + 1) % cycle.length]);
                                      },
                                      borderRadius: BorderRadius.circular(6),
                                      child: Container(
                                        width: 34,
                                        height: 34,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF111214),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          _quickEmoji.isEmpty ? '🙂' : _quickEmoji,
                                          style: const TextStyle(fontSize: 16),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: SizedBox(
                                        height: 34,
                                        child: TextField(
                                          controller: _quickStatusCtrl,
                                          style: const TextStyle(fontSize: 12.5),
                                          onSubmitted: (_) => _saveQuickStatus(),
                                          decoration: const InputDecoration(
                                            hintText: 'Qual a boa de hoje?',
                                            contentPadding:
                                                EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    SizedBox(
                                      height: 34,
                                      child: ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 10),
                                        ),
                                        onPressed: _saveQuickStatus,
                                        child: const Text('Salvar', style: TextStyle(fontSize: 12)),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        const Divider(height: 8, color: Color(0xFF2B2D31)),
                        _PopoutMenuRow(
                          icon: Icons.switch_account_rounded,
                          label: 'Trocar de conta',
                          trailing: const Icon(Icons.chevron_right_rounded,
                              size: 18, color: VoxColors.textMuted),
                          onTap: () {
                            Navigator.pop(context);
                            showLogoutOrSwitchAccountDialog(context, widget.controller);
                          },
                        ),
                        _PopoutMenuRow(
                          icon: Icons.content_copy_rounded,
                          label: 'Copiar nome de usuário',
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: user.handle));
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Usuário "${user.handle}" copiado!')),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!isDesktop) {
      return Center(child: SingleChildScrollView(child: cardContent));
    }

    return Stack(
      children: [
        Positioned(
          left: 78,
          bottom: 62,
          child: cardContent,
        ),
      ],
    );
  }

  void _saveQuickStatus() {
    widget.controller.updateProfile(
      statusEmoji: _quickEmoji,
      customStatus: _quickStatusCtrl.text.trim(),
    );
    setState(() => _editingStatus = false);
  }
}

class _PopoutMenuRow extends StatelessWidget {
  const _PopoutMenuRow({
    this.icon,
    this.leading,
    required this.label,
    this.trailing,
    required this.onTap,
  });

  final IconData? icon;
  final Widget? leading;
  final String label;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            if (leading != null)
              SizedBox(width: 18, child: Center(child: leading!))
            else if (icon != null)
              Icon(icon, size: 17, color: VoxColors.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: VoxColors.textPrimary,
                ),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

class _UserSettingsWorkspace extends StatefulWidget {
  const _UserSettingsWorkspace({
    required this.controller,
    required this.initialTab,
  });

  final AppController controller;
  final SettingsTab initialTab;

  @override
  State<_UserSettingsWorkspace> createState() => _UserSettingsWorkspaceState();
}

class _UserSettingsWorkspaceState extends State<_UserSettingsWorkspace>
    with SingleTickerProviderStateMixin {
  static const List<String> _quickEmojis = ['🎮', '💻', '🎧', '🔥', '☕', '🚀', '💤', '✨', '📚', '🎵'];
  static const List<String> _quickPronouns = ['ele/dele', 'ela/dela', 'elu/delu'];

  late SettingsTab _tab;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  // Sub-tabs matching current Discord
  bool _accountStandingSubTab = false; // false = Segurança, true = Status da Conta
  bool _serverProfileSubTab = false; // false = Perfil Principal, true = Perfis por Servidor

  // Shake animation for Discord's "Cuidado — você tem alterações não salvas!" warning
  late final AnimationController _shakeCtrl;
  bool _unsavedAlertFlash = false;

  // Global Draft Profile Fields
  late TextEditingController _nameCtrl;
  late TextEditingController _pronounsCtrl;
  late TextEditingController _statusCtrl;
  final FocusNode _statusFocusNode = FocusNode();
  late TextEditingController _bioCtrl;
  late PresenceStatus _draftStatus;
  late String _draftEmoji;
  late String _draftAvatarColor;
  late String _draftBannerColor;
  late String _draftBannerStyle;
  late String _draftProfileFlag;
  late String _draftAvatarFrame;
  String? _draftPhotoUrl;
  String? _draftBannerUrl;
  Uint8List? _pendingAvatarBytes;
  String? _pendingAvatarName;
  bool _clearAvatarPhoto = false;
  Uint8List? _pendingBannerBytes;
  String? _pendingBannerName;
  bool _clearBannerPhoto = false;
  bool _savingProfile = false;
  String? _profileFeedback;
  bool _profileFeedbackError = false;

  // Per-Server Draft Profile Fields
  String? _targetServerId;
  final _serverNickCtrl = TextEditingController();
  String _initialServerNick = '';
  String? _existingServerAvatarUrl;
  String? _existingServerBannerUrl;
  Uint8List? _pendingServerAvatarBytes;
  String? _pendingServerAvatarName;
  bool _clearServerAvatar = false;
  Uint8List? _pendingServerBannerBytes;
  String? _pendingServerBannerName;
  bool _clearServerBanner = false;
  bool _loadingServerMember = false;
  bool _savingServerProfile = false;
  String? _serverFeedback;
  bool _serverFeedbackError = false;

  // Account & Password Fields
  bool _revealEmail = false;
  bool _showPasswordForm = false;
  final _curPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  bool _changingPassword = false;
  String? _passwordFeedback;
  bool _passwordError = false;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _loadDraftFromCurrentUser();
    final initialSrv = widget.controller.selectedServer ??
        (widget.controller.servers.isNotEmpty ? widget.controller.servers.first : null);
    if (initialSrv != null) {
      _selectTargetServerForProfile(initialSrv.id);
    }
  }

  void _loadDraftFromCurrentUser() {
    final me = widget.controller.currentUser;
    _nameCtrl = TextEditingController(text: me?.displayName ?? '');
    _pronounsCtrl = TextEditingController(text: me?.pronouns ?? '');
    _statusCtrl = TextEditingController(text: me?.customStatus ?? '');
    _bioCtrl = TextEditingController(text: me?.bio ?? '');
    _draftStatus = me?.status ?? PresenceStatus.online;
    _draftEmoji = me?.statusEmoji ?? '';
    _draftAvatarColor = me?.avatarColor ?? '#5865F2';
    _draftBannerColor = me?.bannerColor ?? '#5865F2';
    _draftBannerStyle = me?.bannerStyle ?? 'solid';
    _draftProfileFlag = me?.profileFlag ?? '';
    _draftAvatarFrame = me?.avatarFrame ?? 'none';
    _draftPhotoUrl = me?.photoUrl;
    _draftBannerUrl = me?.bannerUrl;
    _pendingAvatarBytes = null;
    _pendingAvatarName = null;
    _clearAvatarPhoto = false;
    _pendingBannerBytes = null;
    _pendingBannerName = null;
    _clearBannerPhoto = false;
  }

  Future<void> _selectTargetServerForProfile(String serverId) async {
    _targetServerId = serverId;
    _pendingServerAvatarBytes = null;
    _pendingServerAvatarName = null;
    _clearServerAvatar = false;
    _pendingServerBannerBytes = null;
    _pendingServerBannerName = null;
    _clearServerBanner = false;
    _serverFeedback = null;

    final uid = widget.controller.currentUser?.id;
    if (uid == null) return;

    if (widget.controller.selectedServer?.id == serverId) {
      final myMem = widget.controller.myMembership;
      if (myMem != null) {
        setState(() {
          _initialServerNick = myMem.nickname ?? '';
          _serverNickCtrl.text = _initialServerNick;
          _existingServerAvatarUrl = myMem.serverAvatarUrl;
          _existingServerBannerUrl = myMem.serverBannerUrl;
        });
        return;
      }
    }

    setState(() => _loadingServerMember = true);
    try {
      final details = await widget.controller.api.getServerDetails(serverId);
      final list = (details['members'] as List<dynamic>? ?? [])
          .map((e) => ServerMember.fromJson(e as Map<String, dynamic>))
          .toList();
      ServerMember? mine;
      for (final m in list) {
        if (m.userId == uid) {
          mine = m;
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _initialServerNick = mine?.nickname ?? '';
        _serverNickCtrl.text = _initialServerNick;
        _existingServerAvatarUrl = mine?.serverAvatarUrl;
        _existingServerBannerUrl = mine?.serverBannerUrl;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingServerMember = false);
    }
  }

  bool get _hasUnsavedGlobalChanges {
    final me = widget.controller.currentUser;
    if (me == null) return false;
    if (_pendingAvatarBytes != null || _clearAvatarPhoto) return true;
    if (_pendingBannerBytes != null || _clearBannerPhoto) return true;
    if (_nameCtrl.text.trim() != me.displayName) return true;
    if (_pronounsCtrl.text.trim() != me.pronouns) return true;
    if (_statusCtrl.text.trim() != (me.customStatus ?? '')) return true;
    if (_bioCtrl.text.trim() != me.bio) return true;
    if (_draftStatus != me.status) return true;
    if (_draftEmoji != me.statusEmoji) return true;
    if (_draftAvatarColor.toLowerCase() != me.avatarColor.toLowerCase()) return true;
    if (_draftBannerColor.toLowerCase() != me.bannerColor.toLowerCase()) return true;
    if (_draftBannerStyle != me.bannerStyle) return true;
    if (_draftProfileFlag != me.profileFlag) return true;
    if (_draftAvatarFrame != me.avatarFrame) return true;
    return false;
  }

  bool get _hasUnsavedServerChanges {
    if (_targetServerId == null) return false;
    if (_pendingServerAvatarBytes != null || _clearServerAvatar) return true;
    if (_pendingServerBannerBytes != null || _clearServerBanner) return true;
    if (_serverNickCtrl.text.trim() != _initialServerNick.trim()) return true;
    return false;
  }

  bool get _hasAnyUnsavedProfileChanges =>
      _serverProfileSubTab ? _hasUnsavedServerChanges : _hasUnsavedGlobalChanges;

  void _resetCurrentDraft() {
    setState(() => _unsavedAlertFlash = false);
    if (_serverProfileSubTab) {
      setState(() {
        _serverNickCtrl.text = _initialServerNick;
        _pendingServerAvatarBytes = null;
        _pendingServerAvatarName = null;
        _clearServerAvatar = false;
        _pendingServerBannerBytes = null;
        _pendingServerBannerName = null;
        _clearServerBanner = false;
        _serverFeedback = null;
      });
      return;
    }

    final me = widget.controller.currentUser;
    if (me == null) return;
    setState(() {
      _nameCtrl.text = me.displayName;
      _pronounsCtrl.text = me.pronouns;
      _statusCtrl.text = me.customStatus ?? '';
      _bioCtrl.text = me.bio;
      _draftStatus = me.status;
      _draftEmoji = me.statusEmoji;
      _draftAvatarColor = me.avatarColor;
      _draftBannerColor = me.bannerColor;
      _draftBannerStyle = me.bannerStyle;
      _draftProfileFlag = me.profileFlag;
      _draftAvatarFrame = me.avatarFrame;
      _draftPhotoUrl = me.photoUrl;
      _draftBannerUrl = me.bannerUrl;
      _pendingAvatarBytes = null;
      _pendingAvatarName = null;
      _clearAvatarPhoto = false;
      _pendingBannerBytes = null;
      _pendingBannerName = null;
      _clearBannerPhoto = false;
      _profileFeedback = null;
    });
  }

  void _attemptCloseWorkspace() {
    if (_tab == SettingsTab.profile && _hasAnyUnsavedProfileChanges && !_unsavedAlertFlash) {
      // Exact Discord behavior: first ESC shakes & flashes crimson on the unsaved changes bar!
      setState(() => _unsavedAlertFlash = true);
      _shakeCtrl.forward(from: 0);
      SoundEffects.instance.play(VoxSound.error);
      return;
    }
    Navigator.of(context).pop();
  }

  void _switchTab(SettingsTab next) {
    if (_tab == SettingsTab.profile &&
        next != SettingsTab.profile &&
        _hasAnyUnsavedProfileChanges) {
      setState(() => _unsavedAlertFlash = true);
      _shakeCtrl.forward(from: 0);
      SoundEffects.instance.play(VoxSound.error);
      return;
    }
    setState(() {
      _unsavedAlertFlash = false;
      _tab = next;
    });
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();
    _searchCtrl.dispose();
    _nameCtrl.dispose();
    _pronounsCtrl.dispose();
    _statusCtrl.dispose();
    _statusFocusNode.dispose();
    _bioCtrl.dispose();
    _serverNickCtrl.dispose();
    _curPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatarImage() async {
    final picked = await pickRawAnimatedOrStaticMedia();
    if (picked == null || !mounted) return;
    setState(() {
      _pendingAvatarBytes = picked.bytes;
      _pendingAvatarName = picked.filename;
      _clearAvatarPhoto = false;
      _unsavedAlertFlash = false;
    });
  }

  Future<void> _pickBannerImage() async {
    final picked = await pickRawAnimatedOrStaticMedia();
    if (picked == null || !mounted) return;
    setState(() {
      _pendingBannerBytes = picked.bytes;
      _pendingBannerName = picked.filename;
      _clearBannerPhoto = false;
      _unsavedAlertFlash = false;
    });
  }

  Future<void> _pickServerAvatarImage() async {
    final picked = await pickRawAnimatedOrStaticMedia();
    if (picked == null || !mounted) return;
    setState(() {
      _pendingServerAvatarBytes = picked.bytes;
      _pendingServerAvatarName = picked.filename;
      _clearServerAvatar = false;
      _unsavedAlertFlash = false;
    });
  }

  Future<void> _pickServerBannerImage() async {
    final picked = await pickRawAnimatedOrStaticMedia();
    if (picked == null || !mounted) return;
    setState(() {
      _pendingServerBannerBytes = picked.bytes;
      _pendingServerBannerName = picked.filename;
      _clearServerBanner = false;
      _unsavedAlertFlash = false;
    });
  }

  Future<void> _saveGlobalProfile() async {
    if (_savingProfile) return;
    final trimmedName = _nameCtrl.text.trim();
    if (trimmedName.isEmpty) {
      setState(() {
        _profileFeedbackError = true;
        _profileFeedback = 'O nome exibido não pode ficar vazio.';
      });
      return;
    }

    setState(() {
      _savingProfile = true;
      _profileFeedback = null;
      _unsavedAlertFlash = false;
    });

    try {
      String? nextPhotoPayload;
      if (_pendingAvatarBytes != null && _pendingAvatarName != null) {
        nextPhotoPayload = await widget.controller.api.uploadImageBytes(
          _pendingAvatarBytes!,
          _pendingAvatarName!,
        );
      } else if (_clearAvatarPhoto) {
        nextPhotoPayload = '';
      }

      String? nextBannerPayload;
      if (_pendingBannerBytes != null && _pendingBannerName != null) {
        nextBannerPayload = await widget.controller.api.uploadImageBytes(
          _pendingBannerBytes!,
          _pendingBannerName!,
        );
      } else if (_clearBannerPhoto) {
        nextBannerPayload = '';
      }

      await widget.controller.updateProfile(
        displayName: trimmedName,
        pronouns: _pronounsCtrl.text.trim(),
        bio: _bioCtrl.text.trim(),
        status: _draftStatus,
        statusEmoji: _draftEmoji,
        customStatus: _statusCtrl.text.trim(),
        avatarColor: _draftAvatarColor,
        bannerColor: _draftBannerColor,
        bannerStyle: _draftBannerStyle,
        profileFlag: _draftProfileFlag,
        avatarFrame: _draftAvatarFrame,
        photoUrl: nextPhotoPayload,
        bannerUrl: nextBannerPayload,
      );

      if (!mounted) return;
      final fresh = widget.controller.currentUser;
      setState(() {
        _draftPhotoUrl = fresh?.photoUrl;
        _draftBannerUrl = fresh?.bannerUrl;
        _pendingAvatarBytes = null;
        _pendingAvatarName = null;
        _clearAvatarPhoto = false;
        _pendingBannerBytes = null;
        _pendingBannerName = null;
        _clearBannerPhoto = false;
        _profileFeedbackError = false;
        _profileFeedback = 'Alterações de perfil salvas!';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _profileFeedbackError = true;
        _profileFeedback = SecuritySanitizer.redact(e);
      });
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _saveServerProfile() async {
    final srvId = _targetServerId;
    if (srvId == null || _savingServerProfile) return;

    setState(() {
      _savingServerProfile = true;
      _serverFeedback = null;
      _unsavedAlertFlash = false;
    });

    try {
      String? avatarPayload;
      if (_pendingServerAvatarBytes != null && _pendingServerAvatarName != null) {
        avatarPayload = await widget.controller.api.uploadImageBytes(
          _pendingServerAvatarBytes!,
          _pendingServerAvatarName!,
        );
      } else if (_clearServerAvatar) {
        avatarPayload = '';
      }

      String? bannerPayload;
      if (_pendingServerBannerBytes != null && _pendingServerBannerName != null) {
        bannerPayload = await widget.controller.api.uploadImageBytes(
          _pendingServerBannerBytes!,
          _pendingServerBannerName!,
        );
      } else if (_clearServerBanner) {
        bannerPayload = '';
      }

      final updated = await widget.controller.updateServerProfile(
        serverId: srvId,
        nickname: _serverNickCtrl.text.trim(),
        serverAvatarUrl: avatarPayload,
        serverBannerUrl: bannerPayload,
      );

      if (!mounted) return;
      setState(() {
        _initialServerNick = updated.nickname ?? '';
        _serverNickCtrl.text = _initialServerNick;
        _existingServerAvatarUrl = updated.serverAvatarUrl;
        _existingServerBannerUrl = updated.serverBannerUrl;
        _pendingServerAvatarBytes = null;
        _pendingServerAvatarName = null;
        _clearServerAvatar = false;
        _pendingServerBannerBytes = null;
        _pendingServerBannerName = null;
        _clearServerBanner = false;
        _serverFeedbackError = false;
        _serverFeedback = 'Perfil neste servidor salvo!';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _serverFeedbackError = true;
        _serverFeedback = SecuritySanitizer.redact(e);
      });
    } finally {
      if (mounted) setState(() => _savingServerProfile = false);
    }
  }

  Future<void> _submitPasswordChange() async {
    if (_changingPassword) return;
    final cur = _curPassCtrl.text;
    final next = _newPassCtrl.text;
    final confirm = _confirmPassCtrl.text;

    if (cur.isEmpty || next.length < 8) {
      setState(() {
        _passwordError = true;
        _passwordFeedback = 'Informe sua senha atual e uma nova senha com 8+ caracteres.';
      });
      return;
    }
    if (next != confirm) {
      setState(() {
        _passwordError = true;
        _passwordFeedback = 'A confirmação da nova senha não coincide.';
      });
      return;
    }

    setState(() {
      _changingPassword = true;
      _passwordFeedback = null;
    });

    try {
      await widget.controller.changePassword(currentPassword: cur, newPassword: next);
      _curPassCtrl.clear();
      _newPassCtrl.clear();
      _confirmPassCtrl.clear();
      if (!mounted) return;
      setState(() {
        _passwordError = false;
        _showPasswordForm = false;
        _passwordFeedback = 'Senha alterada com sucesso e token de sessão renovado!';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _passwordError = true;
        _passwordFeedback = SecuritySanitizer.redact(e);
      });
    } finally {
      if (mounted) setState(() => _changingPassword = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final screen = MediaQuery.of(context).size;
        final isCompact = screen.width < 940;
        final showUnsavedBar = _tab == SettingsTab.profile && _hasAnyUnsavedProfileChanges;

        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): _attemptCloseWorkspace,
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: VoxColors.graphiteChat,
              body: SafeArea(
                child: Column(
                  children: [
                    if (isCompact) _buildCompactTopNav(context),
                    Expanded(
                      child: Stack(
                        children: [
                          // Authentic Discord Centered 2-Zone Full-Bleed Split Layout
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!isCompact)
                                Expanded(
                                  flex: 3,
                                  child: Container(
                                    color: VoxColors.graphiteSidebar,
                                    alignment: Alignment.topRight,
                                    child: SizedBox(
                                      width: 228,
                                      child: _buildDiscordLeftNav(context),
                                    ),
                                  ),
                                ),
                              Expanded(
                                flex: 7,
                                child: Container(
                                  color: VoxColors.graphiteChat,
                                  alignment: Alignment.topLeft,
                                  child: (_tab == SettingsTab.profile && !isCompact)
                                      ? Padding(
                                          padding: const EdgeInsets.fromLTRB(40, 42, 32, 0),
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Flexible(
                                                child: ConstrainedBox(
                                                  constraints: const BoxConstraints(maxWidth: 820),
                                                  child: _buildProfilesTab(
                                                    context,
                                                    false,
                                                    bottomPad: showUnsavedBar ? 116 : 36,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 24),
                                              _EscCloseButton(onClose: _attemptCloseWorkspace),
                                            ],
                                          ),
                                        )
                                      : SingleChildScrollView(
                                          padding: EdgeInsets.fromLTRB(
                                            isCompact ? 18 : 40,
                                            isCompact ? 20 : 48,
                                            isCompact ? 18 : 32,
                                            showUnsavedBar ? 116 : 48,
                                          ),
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Flexible(
                                                child: ConstrainedBox(
                                                  constraints: const BoxConstraints(maxWidth: 740),
                                                  child: _buildActiveTabBody(context, isCompact),
                                                ),
                                              ),
                                              if (!isCompact) ...[
                                                const SizedBox(width: 24),
                                                _EscCloseButton(onClose: _attemptCloseWorkspace),
                                              ],
                                            ],
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),

                          // Discord Floating Bottom "Cuidado — você tem alterações não salvas!" Bar
                          Positioned(
                            left: isCompact ? 14 : 240,
                            right: 24,
                            bottom: 20,
                            child: IgnorePointer(
                              ignoring: !showUnsavedBar,
                              child: AnimatedSlide(
                                duration: const Duration(milliseconds: 190),
                                curve: Curves.easeOutQuart,
                                offset: showUnsavedBar ? Offset.zero : const Offset(0, 1.4),
                                child: AnimatedOpacity(
                                  duration: const Duration(milliseconds: 160),
                                  opacity: showUnsavedBar ? 1.0 : 0.0,
                                  child: Align(
                                    alignment: Alignment.bottomLeft,
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(maxWidth: 740),
                                      child: AnimatedBuilder(
                                        animation: _shakeCtrl,
                                        builder: (ctx, child) {
                                          final dx = math.sin(_shakeCtrl.value * math.pi * 4) *
                                              10.0 *
                                              (1.0 - _shakeCtrl.value);
                                          return Transform.translate(
                                            offset: Offset(dx, 0),
                                            child: child,
                                          );
                                        },
                                        child: _buildDiscordUnsavedBar(),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCompactTopNav(BuildContext context) {
    return Container(
      color: VoxColors.graphiteSidebar,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _tab.label,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                onPressed: _attemptCloseWorkspace,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: SettingsTab.values.map((t) {
                final selected = _tab == t;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    selected: selected,
                    label: Text(t.label, style: const TextStyle(fontSize: 12)),
                    onSelected: (_) => _switchTab(t),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiscordLeftNav(BuildContext context) {
    final q = _searchQuery.trim().toLowerCase();
    final filteredTabs = SettingsTab.values.where((t) {
      if (q.isEmpty) return true;
      return t.label.toLowerCase().contains(q) || t.keywords.contains(q);
    }).toList();

    final userGroup = filteredTabs.where((t) => t.group == SettingsGroup.user).toList();
    final appGroup = filteredTabs.where((t) => t.group == SettingsGroup.app).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 48, 12, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Discord Search Input
          SizedBox(
            height: 34,
            child: TextField(
              controller: _searchCtrl,
              style: const TextStyle(fontSize: 13),
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Buscar',
                hintStyle: const TextStyle(fontSize: 13, color: VoxColors.textMuted),
                filled: true,
                fillColor: VoxColors.graphiteDeepest,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                prefixIcon: const Icon(Icons.search_rounded, size: 17, color: VoxColors.textMuted),
                prefixIconConstraints: const BoxConstraints(minWidth: 32),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.close_rounded, size: 15, color: VoxColors.textMuted),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (userGroup.isNotEmpty) ...[
                    _NavGroupHeader(SettingsGroup.user.heading),
                    ...userGroup.map(_buildNavItem),
                  ],
                  if (userGroup.isNotEmpty && appGroup.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                      child: Divider(height: 1, color: VoxColors.graphiteBorder),
                    ),
                  if (appGroup.isNotEmpty) ...[
                    _NavGroupHeader(SettingsGroup.app.heading),
                    ...appGroup.map(_buildNavItem),
                  ],
                  if (filteredTabs.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'Nenhuma configuração encontrada.',
                        style: TextStyle(fontSize: 12, color: VoxColors.textMuted),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                    child: Divider(height: 1, color: VoxColors.graphiteBorder),
                  ),

                  // Discord "Sair" item
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    hoverColor: VoxColors.crimson.withValues(alpha: 0.14),
                    onTap: () {
                      Navigator.pop(context);
                      showLogoutOrSwitchAccountDialog(context, widget.controller);
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Sair',
                              style: TextStyle(
                                color: VoxColors.crimson,
                                fontWeight: FontWeight.w500,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Icon(Icons.logout_rounded, size: 17, color: VoxColors.crimson),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      'Stable v${VoxConfig.appVersion} (${VoxConfig.appBuildNumber})\nWindows 64-bit • Elixir + Go',
                      style: const TextStyle(
                        fontSize: 11,
                        height: 1.45,
                        color: VoxColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem(SettingsTab t) {
    final selected = _tab == t;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? VoxColors.graphiteElevated : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => _switchTab(t),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7.5),
            child: Row(
              children: [
                Icon(
                  t.icon,
                  size: 18,
                  color: selected ? VoxColors.textPrimary : VoxColors.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    t.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? VoxColors.textPrimary : VoxColors.textSecondary,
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

  Widget _buildDiscordUnsavedBar() {
    final busy = _savingProfile || _savingServerProfile;
    final bg = _unsavedAlertFlash ? VoxColors.crimson : const Color(0xFF111214);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Cuidado: você tem alterações não salvas!',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
          ),
          TextButton(
            onPressed: busy ? null : _resetCurrentDraft,
            child: const Text(
              'Redefinir',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF248046),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
            ),
            onPressed: busy
                ? null
                : (_serverProfileSubTab ? _saveServerProfile : _saveGlobalProfile),
            child: busy
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text(
                    'Salvar alterações',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTabBody(BuildContext context, bool isCompact) {
    switch (_tab) {
      case SettingsTab.account:
        return _buildMyAccountTab(context);
      case SettingsTab.profile:
        return _buildProfilesTab(context, isCompact);
      case SettingsTab.privacyAndChat:
        return _buildContentAndSocialTab(context);
      case SettingsTab.appearance:
        return _buildAppearanceTab(context);
      case SettingsTab.accessibility:
        return _buildAccessibilityTab(context);
      case SettingsTab.voiceAndSound:
        return _InlineVoiceVideoPanel(controller: widget.controller);
      case SettingsTab.emojisAndGifs:
        return _buildChatAndEmojisTab(context);
      case SettingsTab.notifications:
        return _buildNotificationsAndSoundsTab(context);
      case SettingsTab.streamerMode:
        return _buildStreamerModeTab(context);
      case SettingsTab.serverAndUpdates:
        return _buildServerAndAdvancedTab(context);
    }
  }

  // ===========================================================================
  // 1. MINHA CONTA (EXACT MODERN DISCORD MY ACCOUNT + STANDING)
  // ===========================================================================
  Widget _buildMyAccountTab(BuildContext context) {
    final me = widget.controller.currentUser;
    if (me == null) return const SizedBox.shrink();

    final streamer = widget.controller.isStreamerModeActive;
    final rawEmail = me.email ?? 'Não informado';
    final maskedEmail = _maskEmail(rawEmail);
    final shownEmail = (_revealEmail && !streamer) ? rawEmail : maskedEmail;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _DiscordPageTitle('Minha Conta'),
        const SizedBox(height: 16),
        _DiscordUnderlineTabs(
          tabs: const ['Segurança', 'Status da Conta'],
          selectedIndex: _accountStandingSubTab ? 1 : 0,
          onChanged: (i) => setState(() => _accountStandingSubTab = i == 1),
        ),
        const SizedBox(height: 24),

        if (_accountStandingSubTab)
          _buildAccountStandingCard(me)
        else ...[
          // Authentic Discord My Account Hero Card (Banner + Overlapping Avatar + Inner Rows)
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1E1F22),
              borderRadius: BorderRadius.circular(10),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SizedBox(
                  height: 164,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: 100,
                        child: AnimatedProfileBanner(
                          bannerColor: me.bannerColor,
                          bannerUrl: me.bannerUrl,
                          bannerStyle: me.bannerStyle,
                          profileFlag: me.profileFlag,
                        ),
                      ),
                      Positioned(
                        left: 16,
                        top: 72,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: Color(0xFF1E1F22),
                            shape: BoxShape.circle,
                          ),
                          child: AvatarWithStatus(
                            name: me.displayName,
                            colorHex: me.avatarColor,
                            photoUrl: me.photoUrl,
                            avatarFrame: me.avatarFrame,
                            size: 76,
                            status: me.status,
                            statusCutoutColor: const Color(0xFF1E1F22),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 112,
                        right: 16,
                        top: 112,
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          me.displayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 19,
                                            fontWeight: FontWeight.w700,
                                            color: VoxColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      if (me.profileFlag.isNotEmpty) ...[
                                        const SizedBox(width: 8),
                                        ProfileFlagBadge(
                                            flagId: me.profileFlag, width: 18, height: 12),
                                      ],
                                    ],
                                  ),
                                  Text(
                                    '@${me.handle}',
                                    style: const TextStyle(
                                        fontSize: 12.5, color: VoxColors.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: VoxColors.blurple,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                shape:
                                    RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                              ),
                              onPressed: () => _switchTab(SettingsTab.profile),
                              child: const Text(
                                'Editar perfil de usuário',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Inner Discord Field Box
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: VoxColors.graphiteSidebar,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    children: [
                      _DiscordAccountFieldRow(
                        label: 'NOME EXIBIDO',
                        value: me.displayName,
                        actionLabel: 'Editar',
                        onAction: () => _switchTab(SettingsTab.profile),
                      ),
                      const SizedBox(height: 18),
                      _DiscordAccountFieldRow(
                        label: 'NOME DE USUÁRIO',
                        value: me.handle,
                        actionLabel: 'Copiar',
                        onAction: () {
                          Clipboard.setData(ClipboardData(text: me.handle));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Nome de usuário copiado!')),
                          );
                        },
                      ),
                      const SizedBox(height: 18),
                      _DiscordAccountFieldRow(
                        label: 'E-MAIL',
                        value: shownEmail,
                        inlineLinkLabel:
                            streamer ? null : (_revealEmail ? 'Ocultar' : 'Mostrar'),
                        onInlineLink: streamer
                            ? null
                            : () => setState(() => _revealEmail = !_revealEmail),
                        actionLabel: 'Copiar',
                        onAction: streamer
                            ? null
                            : () {
                                Clipboard.setData(ClipboardData(text: rawEmail));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('E-mail copiado!')),
                                );
                              },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 32),
          Divider(height: 1, color: VoxColors.graphiteBorder),
          const SizedBox(height: 28),

          const Text(
            'Senha e Autenticação',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: VoxColors.blurple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                ),
                onPressed: () => setState(() => _showPasswordForm = !_showPasswordForm),
                child: Text(
                  _showPasswordForm ? 'Cancelar alteração de senha' : 'Alterar senha',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  showLogoutOrSwitchAccountDialog(context, widget.controller);
                },
                icon: const Icon(Icons.switch_account_rounded, size: 17),
                label: const Text('Trocar de Conta'),
              ),
            ],
          ),

          if (_passwordFeedback != null && !_showPasswordForm) ...[
            const SizedBox(height: 14),
            _FeedbackBanner(message: _passwordFeedback!, isError: _passwordError),
          ],

          if (_showPasswordForm) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: VoxColors.graphiteSidebar,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: VoxColors.graphiteBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _DiscordFieldLabel('SENHA ATUAL'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _curPassCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(hintText: 'Digite sua senha atual'),
                  ),
                  const SizedBox(height: 14),
                  const _DiscordFieldLabel('NOVA SENHA'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _newPassCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(hintText: 'Mínimo de 8 caracteres'),
                  ),
                  const SizedBox(height: 14),
                  const _DiscordFieldLabel('CONFIRMAR NOVA SENHA'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _confirmPassCtrl,
                    obscureText: true,
                    onSubmitted: (_) => _submitPasswordChange(),
                    decoration: const InputDecoration(hintText: 'Repita a nova senha'),
                  ),
                  if (_passwordFeedback != null) ...[
                    const SizedBox(height: 12),
                    _FeedbackBanner(message: _passwordFeedback!, isError: _passwordError),
                  ],
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: VoxColors.emerald),
                      onPressed: _changingPassword ? null : _submitPasswordChange,
                      child: Text(_changingPassword ? 'Salvando...' : 'Confirmar nova senha'),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: VoxColors.graphiteSidebar,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: VoxColors.emeraldSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.verified_user_rounded, color: VoxColors.emerald, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Cofre Criptográfico Local Ativo',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        DpapiSecureStore.isSupported
                            ? 'Seus tokens de sessão estão protegidos via Windows DPAPI (crypt32.dll) vinculados à sua conta do Windows.'
                            : 'Seus tokens locais estão armazenados com proteção autenticada.',
                        style: const TextStyle(fontSize: 12.5, color: VoxColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAccountStandingCard(UserProfile me) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: VoxColors.graphiteSidebar,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AvatarWithStatus(
                    name: me.displayName,
                    colorHex: me.avatarColor,
                    photoUrl: me.photoUrl,
                    avatarFrame: me.avatarFrame,
                    size: 64,
                  ),
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: VoxColors.emerald,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.check_rounded, size: 14, color: Colors.white),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 18),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sua conta está tudo certo!',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Obrigado por manter os servidores seguros e respeitosos. Não há nenhuma restrição ou aviso na sua conta.',
                      style: TextStyle(fontSize: 13, color: VoxColors.textSecondary, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: Row(
              children: [
                Expanded(child: Container(height: 8, color: VoxColors.emerald)),
                const SizedBox(width: 3),
                Expanded(child: Container(height: 8, color: VoxColors.graphiteDeepest)),
                const SizedBox(width: 3),
                Expanded(child: Container(height: 8, color: VoxColors.graphiteDeepest)),
                const SizedBox(width: 3),
                Expanded(child: Container(height: 8, color: VoxColors.graphiteDeepest)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Tudo certo!',
                  style: TextStyle(
                      fontSize: 11.5, fontWeight: FontWeight.w700, color: VoxColors.emerald)),
              Text('Limitada', style: TextStyle(fontSize: 11.5, color: VoxColors.textMuted)),
              Text('Muito limitada', style: TextStyle(fontSize: 11.5, color: VoxColors.textMuted)),
              Text('Suspensa', style: TextStyle(fontSize: 11.5, color: VoxColors.textMuted)),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 2. PERFIS (DECLUTTERED STUDIO EDITOR + STICKY LIVE PREVIEW + VISUAL MODALS)
  // ===========================================================================
  Widget _buildProfilesTab(
    BuildContext context,
    bool isCompact, {
    double bottomPad = 40,
  }) {
    final me = widget.controller.currentUser;
    if (me == null) return const SizedBox.shrink();

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _DiscordPageTitle('Perfis'),
        const SizedBox(height: 14),
        _DiscordUnderlineTabs(
          tabs: const ['Perfil Principal', 'Perfis por Servidor'],
          selectedIndex: _serverProfileSubTab ? 1 : 0,
          onChanged: (i) {
            if (_hasAnyUnsavedProfileChanges) {
              setState(() => _unsavedAlertFlash = true);
              _shakeCtrl.forward(from: 0);
              return;
            }
            setState(() => _serverProfileSubTab = i == 1);
          },
        ),
        const SizedBox(height: 20),
      ],
    );

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          if (_serverProfileSubTab)
            _buildDiscordServerProfileEditor(context, me, true, bottomPad: bottomPad)
          else
            _buildDiscordMainProfileEditor(context, me, true, bottomPad: bottomPad),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        Expanded(
          child: _serverProfileSubTab
              ? _buildDiscordServerProfileEditor(context, me, false, bottomPad: bottomPad)
              : _buildDiscordMainProfileEditor(context, me, false, bottomPad: bottomPad),
        ),
      ],
    );
  }

  Future<void> _openAvatarDecorationModal(UserProfile me) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          backgroundColor: VoxColors.graphiteSidebar,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: VoxColors.graphiteBorder),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mudar Decoração de Avatar',
                              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'Escolha um efeito ornamental para destacar seu avatar no chat e nas salas de voz.',
                              style: TextStyle(fontSize: 12.5, color: VoxColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: AvatarFrameOption.all.map((frame) {
                      final selected = _draftAvatarFrame == frame.id;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          setState(() => _draftAvatarFrame = frame.id);
                          setModalState(() {});
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          width: 132,
                          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
                          decoration: BoxDecoration(
                            color: selected ? VoxColors.blurpleTint : VoxColors.graphiteDeepest,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected ? VoxColors.blurple : VoxColors.graphiteBorder,
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              AvatarWithStatus(
                                name: _nameCtrl.text.isEmpty ? me.displayName : _nameCtrl.text,
                                colorHex: _draftAvatarColor,
                                photoUrl: _clearAvatarPhoto ? null : _draftPhotoUrl,
                                memoryPhoto: _pendingAvatarBytes,
                                avatarFrame: frame.id,
                                size: 62,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                frame.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                  color: selected ? VoxColors.textPrimary : VoxColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 22),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _DiscordPrimaryBtn(
                      label: 'Concluir escolha',
                      onTap: () => Navigator.pop(ctx),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openBannerEffectsAndFlagsModal() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          backgroundColor: VoxColors.graphiteSidebar,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: VoxColors.graphiteBorder),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660, maxHeight: 620),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Efeitos Animados de Faixa e Bandeiras',
                              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'Personalize a arte animada da sua faixa e escolha uma insígnia/bandeira para seu perfil.',
                              style: TextStyle(fontSize: 12.5, color: VoxColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _DiscordFieldLabel('EFEITO VISUAL DA FAIXA'),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: BannerStyleOption.all.map((b) {
                              final selected = _draftBannerStyle == b.id;
                              return InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () {
                                  setState(() {
                                    _draftBannerStyle = b.id;
                                    if (_draftBannerUrl != null || _pendingBannerBytes != null) {
                                      _pendingBannerBytes = null;
                                      _clearBannerPhoto = true;
                                    }
                                  });
                                  setModalState(() {});
                                },
                                child: Container(
                                  width: 192,
                                  decoration: BoxDecoration(
                                    color: VoxColors.graphiteDeepest,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color:
                                          selected ? VoxColors.blurple : VoxColors.graphiteBorder,
                                      width: selected ? 2 : 1,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      SizedBox(
                                        height: 54,
                                        child: AnimatedProfileBanner(
                                          bannerColor: _draftBannerColor,
                                          bannerStyle: b.id,
                                          profileFlag:
                                              _draftProfileFlag.isEmpty ? 'br' : _draftProfileFlag,
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 8),
                                        child: Text(
                                          b.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight:
                                                selected ? FontWeight.w700 : FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 22),
                          const _DiscordFieldLabel('BANDEIRA / INSÍGNIA DO PERFIL'),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: ProfileFlagOption.all.map((flag) {
                              final selected = _draftProfileFlag == flag.id;
                              return InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () {
                                  setState(() {
                                    _draftProfileFlag = flag.id;
                                    if (flag.id.isNotEmpty &&
                                        _draftBannerStyle == 'solid' &&
                                        _draftBannerUrl == null) {
                                      _draftBannerStyle = 'flag_backdrop';
                                    } else if (flag.id.isEmpty &&
                                        _draftBannerStyle == 'flag_backdrop') {
                                      _draftBannerStyle = 'solid';
                                    }
                                  });
                                  setModalState(() {});
                                },
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? VoxColors.blurpleTint
                                        : VoxColors.graphiteDeepest,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color:
                                          selected ? VoxColors.blurple : VoxColors.graphiteBorder,
                                      width: selected ? 1.8 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (flag.id.isNotEmpty) ...[
                                        ProfileFlagBadge(flagId: flag.id, width: 24, height: 16),
                                        const SizedBox(width: 8),
                                      ] else ...[
                                        const Icon(Icons.block_rounded,
                                            size: 15, color: VoxColors.textMuted),
                                        const SizedBox(width: 6),
                                      ],
                                      Text(
                                        flag.label,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight:
                                              selected ? FontWeight.w700 : FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _DiscordPrimaryBtn(
                      label: 'Aplicar ao perfil',
                      onTap: () => Navigator.pop(ctx),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openColorPaletteModal({
    required String title,
    required List<String> palette,
    required String currentHex,
    required ValueChanged<String> onPick,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: VoxColors.graphiteSidebar,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: VoxColors.graphiteBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: palette.map((hex) {
                    final sel = hex.toLowerCase() == currentHex.toLowerCase();
                    return _DiscordColorSwatch(
                      hex: hex,
                      size: 44,
                      selected: sel,
                      onTap: () {
                        onPick(hex);
                        Navigator.pop(ctx);
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDiscordMainProfileEditor(
    BuildContext context,
    UserProfile me,
    bool isCompact, {
    double bottomPad = 40,
  }) {
    final currentFrameLabel = AvatarFrameOption.fromId(_draftAvatarFrame).label;
    final currentStyleLabel = BannerStyleOption.fromId(_draftBannerStyle).label;
    final currentFlagLabel = ProfileFlagOption.fromId(_draftProfileFlag).label;
    final previewName = _nameCtrl.text.trim().isEmpty ? me.displayName : _nameCtrl.text.trim();

    const themePresets = <({String label, String primary, String accent})>[
      (label: 'Índigo', primary: '#5865F2', accent: '#5865F2'),
      (label: 'Cyber', primary: '#1E293B', accent: '#EB459E'),
      (label: 'Esmeralda', primary: '#064E3B', accent: '#23A55A'),
      (label: 'Imperial', primary: '#1E1B18', accent: '#F0B232'),
      (label: 'Carmesim', primary: '#7F1D1D', accent: '#F23F43'),
    ];

    final previewColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _DiscordFieldLabel('PRÉVIA AO VIVO'),
        const SizedBox(height: 8),
        UserProfileCard(
          width: isCompact ? double.infinity : 336,
          displayName: previewName,
          handle: me.handle,
          avatarColor: _draftAvatarColor,
          themeAccentColor: _draftAvatarColor,
          photoUrl: _clearAvatarPhoto ? null : _draftPhotoUrl,
          memoryPhoto: _pendingAvatarBytes,
          bannerColor: _draftBannerColor,
          bannerUrl: _clearBannerPhoto ? null : _draftBannerUrl,
          memoryBanner: _pendingBannerBytes,
          bannerStyle: _draftBannerStyle,
          profileFlag: _draftProfileFlag,
          avatarFrame: _draftAvatarFrame,
          pronouns: _pronounsCtrl.text,
          bio: _bioCtrl.text,
          status: _draftStatus,
          statusEmoji: _draftEmoji,
          customStatus: _statusCtrl.text,
          roleName: widget.controller.myMembership?.roleName,
          roleColor: widget.controller.myMembership?.roleColor,
          createdAt: me.createdAt,
          onEditAvatar: _pickAvatarImage,
          onEditBanner: _pickBannerImage,
          onEditStatus: () => _statusFocusNode.requestFocus(),
          showExampleMessageInput: true,
        ),
        const SizedBox(height: 12),
        // Mini Live Chat Message Strip right under the Profile Card!
        Container(
          width: isCompact ? double.infinity : 336,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: VoxColors.graphiteBorder),
          ),
          child: Row(
            children: [
              AvatarWithStatus(
                name: previewName,
                colorHex: _draftAvatarColor,
                photoUrl: _clearAvatarPhoto ? null : _draftPhotoUrl,
                memoryPhoto: _pendingAvatarBytes,
                avatarFrame: _draftAvatarFrame,
                size: 36,
                status: _draftStatus,
                statusCutoutColor: VoxColors.graphiteSidebar,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            previewName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                        ),
                        if (_draftProfileFlag.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          ProfileFlagBadge(flagId: _draftProfileFlag, width: 16, height: 11),
                        ],
                        const SizedBox(width: 6),
                        const Text(
                          'Hoje às 21:59',
                          style: TextStyle(fontSize: 10.5, color: VoxColors.textMuted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Assim você aparece nas mensagens do chat!',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: VoxColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final leftControls = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_profileFeedback != null) ...[
          _FeedbackBanner(message: _profileFeedback!, isError: _profileFeedbackError),
          const SizedBox(height: 16),
        ],

        // 1. IDENTIDADE: Nome Exibido & Pronomes lado a lado
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _DiscordFieldLabel('NOME EXIBIDO'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _nameCtrl,
                    maxLength: 40,
                    onChanged: (_) => setState(() => _unsavedAlertFlash = false),
                    decoration: InputDecoration(
                      hintText: me.handle,
                      counterText: '',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _DiscordFieldLabel('PRONOMES'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _pronounsCtrl,
                    maxLength: 40,
                    onChanged: (_) => setState(() => _unsavedAlertFlash = false),
                    decoration: const InputDecoration(
                      hintText: 'Ex: ele/dele',
                      counterText: '',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Text('Sugestões: ', style: TextStyle(fontSize: 11.5, color: VoxColors.textMuted)),
            ..._quickPronouns.map((p) {
              final active = _pronounsCtrl.text.trim() == p;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  onTap: () => setState(() => _pronounsCtrl.text = active ? '' : p),
                  child: Text(
                    p,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: active ? VoxColors.blurple : VoxColors.textSecondary,
                    ),
                  ),
                ),
              );
            }),
          ],
        ),

        const _DiscordSectionDivider(),

        // 2. AVATAR E DECORAÇÃO (Clean Studio Card instead of 7 loose boxes!)
        const _DiscordFieldLabel('AVATAR E DECORAÇÃO'),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: VoxColors.graphiteBorder),
          ),
          child: Row(
            children: [
              AvatarWithStatus(
                name: previewName,
                colorHex: _draftAvatarColor,
                photoUrl: _clearAvatarPhoto ? null : _draftPhotoUrl,
                memoryPhoto: _pendingAvatarBytes,
                avatarFrame: _draftAvatarFrame,
                size: 54,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _DiscordPrimaryBtn(
                          label: 'Mudar Avatar',
                          onTap: _pickAvatarImage,
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                          ),
                          onPressed: () => _openAvatarDecorationModal(me),
                          icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                          label: Text(
                            'Decoração: $currentFrameLabel',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                    if (_pendingAvatarBytes != null ||
                        (!_clearAvatarPhoto && (_draftPhotoUrl?.isNotEmpty ?? false)))
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: InkWell(
                          onTap: () => setState(() {
                            _pendingAvatarBytes = null;
                            _pendingAvatarName = null;
                            _clearAvatarPhoto = true;
                          }),
                          child: const Text(
                            'Remover foto atual',
                            style: TextStyle(fontSize: 12, color: VoxColors.crimson),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const _DiscordSectionDivider(),

        // 3. FAIXA DO PERFIL (BANNER) E BANDEIRA (Interactive Banner Strip + Showcase Modal!)
        const _DiscordFieldLabel('FAIXA DO PERFIL (.PNG / .GIF) E BANDEIRA'),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: VoxColors.graphiteBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 68,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedProfileBanner(
                      bannerColor: _draftBannerColor,
                      bannerUrl: _clearBannerPhoto ? null : _draftBannerUrl,
                      memoryBanner: _pendingBannerBytes,
                      bannerStyle: _draftBannerStyle,
                      profileFlag: _draftProfileFlag,
                    ),
                    Positioned(
                      left: 10,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '$currentStyleLabel • $currentFlagLabel',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _DiscordPrimaryBtn(
                      label: 'Enviar Imagem / GIF',
                      onTap: _pickBannerImage,
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                      ),
                      onPressed: _openBannerEffectsAndFlagsModal,
                      icon: const Icon(Icons.flag_outlined, size: 16),
                      label: const Text('Efeitos & Bandeiras', style: TextStyle(fontSize: 12.5)),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                      ),
                      onPressed: () => showEmojiGifStudioDialog(
                        context,
                        widget.controller,
                        initialBannerMode: true,
                        onApplyAsProfileBanner: (rawFilename) {
                          setState(() {
                            _draftBannerUrl = VoxConfig.resolveMediaUrl('/api/media/$rawFilename');
                            _pendingBannerBytes = null;
                            _clearBannerPhoto = false;
                          });
                          widget.controller.updateProfile(bannerUrl: rawFilename).then((_) {
                            if (mounted) {
                              setState(() {
                                _draftBannerUrl = widget.controller.currentUser?.bannerUrl;
                              });
                            }
                          });
                        },
                      ),
                      icon: const Icon(Icons.auto_awesome_motion_rounded, size: 16),
                      label: const Text('Estúdio GIF', style: TextStyle(fontSize: 12.5)),
                    ),
                    if (_pendingBannerBytes != null ||
                        (!_clearBannerPhoto && (_draftBannerUrl?.isNotEmpty ?? false)))
                      TextButton(
                        onPressed: () => setState(() {
                          _pendingBannerBytes = null;
                          _pendingBannerName = null;
                          _clearBannerPhoto = true;
                        }),
                        child: const Text(
                          'Remover imagem',
                          style: TextStyle(color: VoxColors.crimson, fontSize: 12.5),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const _DiscordSectionDivider(),

        // 4. TEMA DO PERFIL (Discord 2-Tile Eyedropper Swatches + Curated Dual Presets!)
        const _DiscordFieldLabel('TEMA DE CORES DO CARTÃO'),
        const SizedBox(height: 10),
        Row(
          children: [
            _DiscordThemeTile(
              label: 'Primária',
              hex: _draftBannerColor,
              onTap: () => _openColorPaletteModal(
                title: 'Escolher Cor Primária da Faixa',
                palette: VoxColors.bannerPalette,
                currentHex: _draftBannerColor,
                onPick: (hex) => setState(() => _draftBannerColor = hex),
              ),
            ),
            const SizedBox(width: 14),
            _DiscordThemeTile(
              label: 'Realce',
              hex: _draftAvatarColor,
              onTap: () => _openColorPaletteModal(
                title: 'Escolher Cor de Realce do Cartão',
                palette: VoxColors.rolePalette,
                currentHex: _draftAvatarColor,
                onPick: (hex) => setState(() => _draftAvatarColor = hex),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Combinações rápidas',
                    style: TextStyle(fontSize: 11.5, color: VoxColors.textMuted),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: themePresets.map((tp) {
                      final active = _draftBannerColor.toLowerCase() == tp.primary.toLowerCase() &&
                          _draftAvatarColor.toLowerCase() == tp.accent.toLowerCase();
                      return Tooltip(
                        message: tp.label,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(99),
                          onTap: () => setState(() {
                            _draftBannerColor = tp.primary;
                            _draftAvatarColor = tp.accent;
                          }),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  VoxColors.fromHex(tp.primary),
                                  VoxColors.fromHex(tp.accent),
                                ],
                              ),
                              border: Border.all(
                                color: active ? Colors.white : Colors.white24,
                                width: active ? 2.2 : 1.0,
                              ),
                            ),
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

        const _DiscordSectionDivider(),

        // 5. PRESENÇA E BALÃO DE STATUS (Compact single-bar Discord control!)
        const _DiscordFieldLabel('PRESENÇA E STATUS PERSONALIZADO'),
        const SizedBox(height: 10),
        Row(
          children: [
            SizedBox(
              width: 152,
              child: DropdownButtonFormField<PresenceStatus>(
                initialValue: _draftStatus,
                dropdownColor: VoxColors.graphiteDeepest,
                decoration: const InputDecoration(
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                ),
                items: PresenceStatus.values
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Row(
                          children: [
                            DiscordStatusBadge(
                              status: s,
                              size: 11,
                              borderWidth: 0,
                              cutoutColor: VoxColors.graphiteDeepest,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                s.labelPt,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (s) {
                  if (s != null) setState(() => _draftStatus = s);
                },
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              tooltip: 'Escolher emoji de status',
              color: VoxColors.graphiteDeepest,
              onSelected: (val) => setState(() => _draftEmoji = val),
              itemBuilder: (_) => [
                const PopupMenuItem(value: '', child: Text('Sem emoji')),
                ..._quickEmojis.map(
                  (e) => PopupMenuItem(value: e, child: Text('$e  Usar $e')),
                ),
              ],
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: VoxColors.graphiteDeepest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: VoxColors.graphiteBorder),
                ),
                child: Text(
                  _draftEmoji.isEmpty ? '🙂' : _draftEmoji,
                  style: const TextStyle(fontSize: 19),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _statusCtrl,
                focusNode: _statusFocusNode,
                maxLength: 120,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Qual a boa de hoje?',
                  counterText: '',
                  suffixIcon: (_statusCtrl.text.isNotEmpty || _draftEmoji.isNotEmpty)
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: () => setState(() {
                            _statusCtrl.clear();
                            _draftEmoji = '';
                          }),
                        )
                      : null,
                ),
              ),
            ),
          ],
        ),

        const _DiscordSectionDivider(),

        // 6. SOBRE MIM
        const _DiscordFieldLabel('SOBRE MIM'),
        const SizedBox(height: 8),
        Stack(
          children: [
            TextField(
              controller: _bioCtrl,
              maxLines: 4,
              maxLength: 280,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Apresente-se, coloque seus jogos, stack ou links...',
                counterText: '',
                contentPadding: EdgeInsets.fromLTRB(12, 12, 12, 26),
              ),
            ),
            Positioned(
              right: 10,
              bottom: 8,
              child: Text(
                '${280 - _bioCtrl.text.length}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontFamily: 'JetBrainsMono',
                  color: _bioCtrl.text.length > 250 ? VoxColors.amber : VoxColors.textMuted,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: bottomPad),
      ],
    );

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [previewColumn, const SizedBox(height: 24), leftControls],
      );
    }

    // Desktop: Left Editor scrolls independently while Right PRÉVIA Card stays 100% pinned!
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(right: 14),
            child: leftControls,
          ),
        ),
        const SizedBox(width: 18),
        SingleChildScrollView(
          padding: EdgeInsets.only(bottom: bottomPad),
          child: previewColumn,
        ),
      ],
    );
  }

  Widget _buildDiscordServerProfileEditor(
    BuildContext context,
    UserProfile me,
    bool isCompact, {
    double bottomPad = 40,
  }) {
    final servers = widget.controller.servers;
    if (servers.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: VoxColors.graphiteSidebar,
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text(
          'Você ainda não faz parte de nenhum servidor. Entre ou crie um servidor para configurar apelidos, avatares e faixas diferentes por comunidade.',
          style: TextStyle(color: VoxColors.textSecondary, height: 1.45),
        ),
      );
    }

    final activeSrvId = servers.any((s) => s.id == _targetServerId)
        ? _targetServerId!
        : servers.first.id;
    final activeSrv = servers.firstWhere((s) => s.id == activeSrvId);
    final previewNick = _serverNickCtrl.text.trim();
    final effectivePreviewName = previewNick.isNotEmpty ? previewNick : me.displayName;

    final previewCard = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DiscordFieldLabel('PRÉVIA EM ${activeSrv.name.toUpperCase()}'),
        const SizedBox(height: 8),
        UserProfileCard(
          width: isCompact ? double.infinity : 336,
          displayName: effectivePreviewName,
          globalDisplayName: me.displayName,
          serverNameBadge: activeSrv.name,
          handle: me.handle,
          avatarColor: me.avatarColor,
          themeAccentColor: me.avatarColor,
          photoUrl: _clearServerAvatar ? me.photoUrl : (_existingServerAvatarUrl ?? me.photoUrl),
          memoryPhoto: _pendingServerAvatarBytes,
          bannerColor: me.bannerColor,
          bannerUrl: _clearServerBanner ? me.bannerUrl : (_existingServerBannerUrl ?? me.bannerUrl),
          memoryBanner: _pendingServerBannerBytes,
          bannerStyle: me.bannerStyle,
          profileFlag: me.profileFlag,
          avatarFrame: me.avatarFrame,
          pronouns: me.pronouns,
          bio: me.bio,
          status: me.status,
          statusEmoji: me.statusEmoji,
          customStatus: me.customStatus,
          createdAt: me.createdAt,
          onEditAvatar: _pickServerAvatarImage,
          onEditBanner: _pickServerBannerImage,
          showExampleMessageInput: true,
        ),
      ],
    );

    final leftControls = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Personalize como você aparece especificamente neste servidor sem alterar seu perfil principal.',
          style: TextStyle(fontSize: 13, color: VoxColors.textSecondary),
        ),
        const SizedBox(height: 18),
        const _DiscordFieldLabel('ESCOLHA UM SERVIDOR'),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: activeSrvId,
          dropdownColor: VoxColors.graphiteDeepest,
          items: servers
              .map(
                (s) => DropdownMenuItem(
                  value: s.id,
                  child: Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: VoxColors.fromHex(s.accentColor),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          s.iconInitials,
                          style: const TextStyle(
                              fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              )
              .toList(),
          onChanged: (val) {
            if (val != null) _selectTargetServerForProfile(val);
          },
        ),
        if (_loadingServerMember) ...[
          const SizedBox(height: 10),
          LinearProgressIndicator(color: VoxColors.blurple, minHeight: 3),
        ],
        if (_serverFeedback != null) ...[
          const SizedBox(height: 14),
          _FeedbackBanner(message: _serverFeedback!, isError: _serverFeedbackError),
        ],
        const _DiscordSectionDivider(),

        const _DiscordFieldLabel('APELIDO NO SERVIDOR'),
        const SizedBox(height: 8),
        TextField(
          controller: _serverNickCtrl,
          maxLength: 40,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: me.displayName,
            counterText: '',
            suffixIcon: _serverNickCtrl.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () => setState(() => _serverNickCtrl.clear()),
                  )
                : null,
          ),
        ),

        const _DiscordSectionDivider(),

        const _DiscordFieldLabel('AVATAR EXCLUSIVO NO SERVIDOR'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            _DiscordPrimaryBtn(
              label: 'Mudar avatar',
              onTap: _pickServerAvatarImage,
            ),
            if (_pendingServerAvatarBytes != null ||
                (!_clearServerAvatar && (_existingServerAvatarUrl?.isNotEmpty ?? false)))
              TextButton(
                onPressed: () => setState(() {
                  _pendingServerAvatarBytes = null;
                  _pendingServerAvatarName = null;
                  _clearServerAvatar = true;
                }),
                child: const Text(
                  'Voltar ao avatar principal',
                  style: TextStyle(color: VoxColors.textSecondary, fontSize: 13),
                ),
              ),
          ],
        ),

        const _DiscordSectionDivider(),

        const _DiscordFieldLabel('FAIXA DO PERFIL NO SERVIDOR'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            _DiscordPrimaryBtn(
              label: 'Mudar faixa',
              onTap: _pickServerBannerImage,
            ),
            if (_pendingServerBannerBytes != null ||
                (!_clearServerBanner && (_existingServerBannerUrl?.isNotEmpty ?? false)))
              TextButton(
                onPressed: () => setState(() {
                  _pendingServerBannerBytes = null;
                  _pendingServerBannerName = null;
                  _clearServerBanner = true;
                }),
                child: const Text(
                  'Voltar à faixa principal',
                  style: TextStyle(color: VoxColors.textSecondary, fontSize: 13),
                ),
              ),
          ],
        ),
        SizedBox(height: bottomPad),
      ],
    );

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [previewCard, const SizedBox(height: 24), leftControls],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(right: 14),
            child: leftControls,
          ),
        ),
        const SizedBox(width: 18),
        SingleChildScrollView(
          padding: EdgeInsets.only(bottom: bottomPad),
          child: previewCard,
        ),
      ],
    );
  }

  // ===========================================================================
  // 3. CONTEÚDO E SOCIAL (PRIVACIDADE)
  // ===========================================================================
  Widget _buildContentAndSocialTab(BuildContext context) {
    final me = widget.controller.currentUser;
    final prefs = widget.controller.userPrefs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _DiscordPageTitle('Conteúdo e Social'),
        const SizedBox(height: 20),
        const _DiscordFieldLabel('PERMISSÕES SOCIAIS'),
        const SizedBox(height: 8),
        _DiscordSwitchRow(
          title: 'Mensagens diretas',
          subtitle:
              'Permitir que outros membros de servidores em comum iniciem novas conversas por mensagem direta com você.',
          value: me?.allowDms ?? true,
          onChanged: (v) => widget.controller.updateProfile(allowDms: v),
        ),
        const _DiscordSectionDivider(),
        const _DiscordFieldLabel('MÍDIA SENSÍVEL E PRÉ-VISUALIZAÇÕES'),
        const SizedBox(height: 8),
        _DiscordSwitchRow(
          title: 'Mostrar imagens e GIFs enviados diretamente no bate-papo',
          subtitle:
              'Todas as mídias privadas do BadRolls usam URLs assinadas com HMAC-SHA256 temporário.',
          value: prefs.showImagePreviews,
          onChanged: (v) => widget.controller.updateUserPreferences((p) => p.showImagePreviews = v),
        ),
      ],
    );
  }

  // ===========================================================================
  // 4. APARÊNCIA (LIVE CHAT PREVIEW ON TOP + CIRCULAR THEME SWATCHES)
  // ===========================================================================
  Widget _buildAppearanceTab(BuildContext context) {
    final prefs = widget.controller.userPrefs;
    final me = widget.controller.currentUser;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _DiscordPageTitle('Aparência'),
        const SizedBox(height: 18),

        // Discord Live Chat Preview Window at top of Appearance
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: VoxColors.graphiteChat,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: VoxColors.graphiteBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildAppearanceSampleMsg(
                author: 'Orion Bot',
                colorHex: '#23A55A',
                time: prefs.use24HourTime ? 'Hoje às 18:45' : 'Today at 6:45 PM',
                text: 'E aí! Olha como o bate-papo fica com o tema e a densidade escolhidos.',
                prefs: prefs,
              ),
              const SizedBox(height: 12),
              _buildAppearanceSampleMsg(
                author: me?.displayName ?? 'Você',
                colorHex: me?.avatarColor ?? '#5865F2',
                photoUrl: me?.photoUrl,
                frame: me?.avatarFrame ?? 'none',
                time: prefs.use24HourTime ? 'Hoje às 18:46' : 'Today at 6:46 PM',
                text: 'Pronto para testar voz e compartilhamento de tela hoje de noite!',
                prefs: prefs,
              ),
            ],
          ),
        ),

        const _DiscordSectionDivider(),
        const _DiscordFieldLabel('TEMA'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: VoxThemePreset.values.map((preset) {
            final selected = prefs.themePreset == preset;
            return Tooltip(
              message: '${preset.label}: ${preset.subtitle}',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () =>
                    widget.controller.updateUserPreferences((p) => p.themePreset = preset),
                child: Column(
                  children: [
                    Stack(
                      children: [
                        Container(
                          width: 62,
                          height: 62,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [preset.chat, preset.deepest],
                            ),
                            border: Border.all(
                              color: selected ? VoxColors.blurple : preset.border,
                              width: selected ? 3 : 1.5,
                            ),
                          ),
                        ),
                        if (selected)
                          Positioned(
                            right: 0,
                            top: 0,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: VoxColors.blurple,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.check_rounded,
                                  size: 13, color: Colors.white),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      preset.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? VoxColors.textPrimary : VoxColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),

        const _DiscordSectionDivider(),
        const _DiscordFieldLabel('COR DE DESTAQUE'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: UserPreferences.accentOptions.map((opt) {
            final selected = prefs.accentColorHex.toLowerCase() == opt.hex.toLowerCase();
            return Tooltip(
              message: opt.name,
              child: _DiscordColorSwatch(
                hex: opt.hex,
                size: 38,
                selected: selected,
                onTap: () => widget.controller
                    .updateUserPreferences((p) => p.accentColorHex = opt.hex),
              ),
            );
          }).toList(),
        ),

        const _DiscordSectionDivider(),
        const _DiscordFieldLabel('EXIBIÇÃO DE MENSAGENS'),
        const SizedBox(height: 10),
        ...ChatDensity.values.map((d) {
          final selected = prefs.chatDensity == d;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _DiscordRadioCard(
              selected: selected,
              title: d.label,
              subtitle: d.subtitle,
              onTap: () => widget.controller.updateUserPreferences((p) => p.chatDensity = d),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildAppearanceSampleMsg({
    required String author,
    required String colorHex,
    String? photoUrl,
    String frame = 'none',
    required String time,
    required String text,
    required UserPreferences prefs,
  }) {
    if (prefs.chatDensity == ChatDensity.compact) {
      return Text.rich(
        TextSpan(
          style: TextStyle(fontSize: 13.5 * prefs.chatFontScale, height: 1.4),
          children: [
            TextSpan(
              text: '$time  ',
              style: const TextStyle(fontSize: 11, color: VoxColors.textMuted),
            ),
            TextSpan(
              text: '$author: ',
              style: TextStyle(fontWeight: FontWeight.w700, color: VoxColors.fromHex(colorHex)),
            ),
            TextSpan(text: text, style: const TextStyle(color: VoxColors.textPrimary)),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AvatarWithStatus(
          name: author,
          colorHex: colorHex,
          photoUrl: photoUrl,
          avatarFrame: frame,
          size: 38,
          status: PresenceStatus.online,
          statusCutoutColor: VoxColors.graphiteChat,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    author,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    time,
                    style: const TextStyle(fontSize: 11, color: VoxColors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                text,
                style: TextStyle(
                  fontSize: 14 * prefs.chatFontScale,
                  color: VoxColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 5. ACESSIBILIDADE
  // ===========================================================================
  Widget _buildAccessibilityTab(BuildContext context) {
    final prefs = widget.controller.userPrefs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _DiscordPageTitle('Acessibilidade'),
        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(child: _DiscordFieldLabel('ESCALA DA FONTE DE BATE-PAPO')),
            Text(
              '${(prefs.chatFontScale * 100).round()}%',
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: VoxColors.emerald,
              ),
            ),
          ],
        ),
        Slider(
          value: prefs.chatFontScale,
          min: 0.85,
          max: 1.25,
          divisions: 8,
          activeColor: VoxColors.blurple,
          onChanged: (val) =>
              widget.controller.updateUserPreferences((p) => p.chatFontScale = val),
        ),
        const _DiscordSectionDivider(),
        _DiscordSwitchRow(
          title: 'Ativar movimento reduzido',
          subtitle: 'Reduz a intensidade e a velocidade de animações e transições na interface.',
          value: prefs.reducedMotion,
          onChanged: (v) => widget.controller.updateUserPreferences((p) => p.reducedMotion = v),
        ),
        const SizedBox(height: 14),
        _DiscordSwitchRow(
          title: 'Formato de horário 24 horas',
          subtitle: 'Exibe horários como 18:45 em vez de 6:45 PM.',
          value: prefs.use24HourTime,
          onChanged: (v) => widget.controller.updateUserPreferences((p) => p.use24HourTime = v),
        ),
      ],
    );
  }

  // ===========================================================================
  // 7. BATE-PAPO E EMOJIS (CHAT + GIF89A STUDIO)
  // ===========================================================================
  Widget _buildChatAndEmojisTab(BuildContext context) {
    final prefs = widget.controller.userPrefs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _DiscordPageTitle('Bate-papo e Emojis'),
        const SizedBox(height: 18),
        _DiscordSwitchRow(
          title: 'Pressionar Enter para enviar mensagem',
          subtitle: 'Quando ativado, Shift+Enter quebra linha e Enter envia na hora.',
          value: prefs.sendWithEnter,
          onChanged: (v) => widget.controller.updateUserPreferences((p) => p.sendWithEnter = v),
        ),
        const _DiscordSectionDivider(),
        const _DiscordFieldLabel('ESTÚDIO DE EMOJIS PERSONALIZADOS E GIFS ANIMADOS'),
        const SizedBox(height: 6),
        const Text(
          'Crie seus próprios emojis e GIFs animados para reagir às mensagens ou aplicar na sua faixa de perfil.',
          style: TextStyle(fontSize: 12.5, color: VoxColors.textSecondary),
        ),
        const SizedBox(height: 16),
        EmojiGifStudioPanel(controller: widget.controller),
      ],
    );
  }

  // ===========================================================================
  // 8. NOTIFICAÇÕES E SONS (DISCORD SOUND TABLE WITH PREVIEW PLAY)
  // ===========================================================================
  Widget _buildNotificationsAndSoundsTab(BuildContext context) {
    final prefs = widget.controller.userPrefs;
    final sounds = <(String, VoxSound)>[
      ('Mensagem recebida', VoxSound.message),
      ('Entrar no canal de voz', VoxSound.join),
      ('Sair do canal de voz', VoxSound.leave),
      ('Silenciar microfone (Mute)', VoxSound.mute),
      ('Ativar microfone (Unmute)', VoxSound.unmute),
      ('Desativar áudio (Deafen)', VoxSound.deafen),
      ('Aperte para Falar (PTT ativo)', VoxSound.pttDown),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _DiscordPageTitle('Notificações e Sons'),
        const SizedBox(height: 18),
        _DiscordSwitchRow(
          title: 'Ativar sons da interface e canais de voz',
          subtitle: 'Reproduz avisos sonoros ao entrar/sair de chamadas e alternar microfone.',
          value: prefs.uiSoundsEnabled,
          onChanged: (v) => widget.controller.updateUserPreferences((p) => p.uiSoundsEnabled = v),
        ),
        const SizedBox(height: 12),
        _DiscordSwitchRow(
          title: 'Som de novas mensagens e DMs',
          subtitle: 'Toca notificação sonora quando novas mensagens chegam.',
          value: prefs.messageSoundEnabled,
          onChanged: (v) =>
              widget.controller.updateUserPreferences((p) => p.messageSoundEnabled = v),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(child: _DiscordFieldLabel('VOLUME DOS EFEITOS SONOROS')),
            Text(
              '${(prefs.uiSoundVolume * 100).round()}%',
              style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12),
            ),
          ],
        ),
        Slider(
          value: prefs.uiSoundVolume,
          min: 0.0,
          max: 1.0,
          divisions: 20,
          activeColor: VoxColors.blurple,
          onChanged: (v) => widget.controller.updateUserPreferences((p) => p.uiSoundVolume = v),
        ),
        const _DiscordSectionDivider(),
        const _DiscordFieldLabel('SONS DO APLICATIVO (CLIQUE PARA OUVIR)'),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              for (int i = 0; i < sounds.length; i++) ...[
                if (i > 0) Divider(height: 1, color: VoxColors.graphiteBorder),
                ListTile(
                  dense: true,
                  title: Text(sounds[i].$1,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                  trailing: IconButton(
                    tooltip: 'Ouvir prévia',
                    onPressed: () => SoundEffects.instance.play(sounds[i].$2, force: true),
                    icon: Icon(Icons.volume_up_rounded, size: 19, color: VoxColors.blurple),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 9. MODO STREAMER
  // ===========================================================================
  Widget _buildStreamerModeTab(BuildContext context) {
    final prefs = widget.controller.userPrefs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _DiscordPageTitle('Modo Streamer'),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: prefs.streamerMode ? VoxColors.blurple : VoxColors.graphiteBorder,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: VoxColors.blurpleTint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.shield_rounded, color: VoxColors.blurple, size: 22),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Text(
                  'Oculta automaticamente informações sensíveis (seu e-mail, links de convite e endereço IP do servidor) enquanto você grava ou transmite sua tela.',
                  style: TextStyle(fontSize: 13, color: VoxColors.textSecondary, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        _DiscordSwitchRow(
          title: 'Ativar Modo Streamer',
          subtitle: 'Esconde dados pessoais imediatamente em todas as telas do BadRolls.',
          value: prefs.streamerMode,
          onChanged: (v) => widget.controller.updateUserPreferences((p) => p.streamerMode = v),
        ),
        const SizedBox(height: 14),
        _DiscordSwitchRow(
          title: 'Ativar automaticamente ao compartilhar a tela',
          subtitle:
              'Liga a proteção sempre que você iniciar uma transmissão de tela em um canal de voz.',
          value: prefs.autoStreamerOnShare,
          onChanged: (v) =>
              widget.controller.updateUserPreferences((p) => p.autoStreamerOnShare = v),
        ),
      ],
    );
  }

  // ===========================================================================
  // 10. AVANÇADO E SERVIDOR
  // ===========================================================================
  Widget _buildServerAndAdvancedTab(BuildContext context) {
    final streamer = widget.controller.isStreamerModeActive;
    final serverDisplay = streamer ? '•••••••••••• (Oculto pelo Modo Streamer)' : VoxConfig.apiBaseUrl;
    final downloadPortal = '${VoxConfig.apiBaseUrl}/download';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _DiscordPageTitle('Avançado e Servidor'),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _DiscordFieldLabel('SERVIDOR CONECTADO'),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.dns_rounded, color: VoxColors.emerald, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      serverDisplay,
                      style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 13),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () =>
                        showServerConfigDialog(context, onSaved: () => setState(() {})),
                    child: const Text('Trocar Servidor'),
                  ),
                ],
              ),
              const _DiscordSectionDivider(),
              const _DiscordFieldLabel('ATUALIZAÇÕES E LINK PARA AMIGOS / PRIMO'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _DiscordPrimaryBtn(
                    label: 'Verificar Atualizações',
                    onTap: () => showUpdateAndShareDialog(context, widget.controller),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: downloadPortal));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Link de download copiado!')),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copiar Link de Download (/download)'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _maskEmail(String raw) {
    final idx = raw.indexOf('@');
    if (idx <= 1) return '••••••••';
    return '${'*' * idx}${raw.substring(idx)}';
  }
}

// =============================================================================
// INLINE DISCORD "VOZ E VÍDEO" PANEL (DEVICES, LIVE 36-BAR MIC CHECK, ROBOTS)
// =============================================================================
class _InlineVoiceVideoPanel extends StatefulWidget {
  const _InlineVoiceVideoPanel({required this.controller});
  final AppController controller;

  @override
  State<_InlineVoiceVideoPanel> createState() => _InlineVoiceVideoPanelState();
}

class _InlineVoiceVideoPanelState extends State<_InlineVoiceVideoPanel> {
  final LocalMicLoopbackTester _tester = LocalMicLoopbackTester();
  List<MediaDeviceInfo> _inputs = [];
  List<MediaDeviceInfo> _outputs = [];
  List<MediaDeviceInfo> _cameras = [];
  bool _loadingDevices = true;
  bool _testingMic = false;
  int _micLevel = 0;
  String? _micError;

  @override
  void initState() {
    super.initState();
    _loadDevices();
  }

  @override
  void dispose() {
    _tester.stop();
    super.dispose();
  }

  Future<void> _loadDevices() async {
    setState(() => _loadingDevices = true);
    final res = await widget.controller.voiceService.listMediaDevices();
    if (!mounted) return;
    setState(() {
      _inputs = res.inputs;
      _outputs = res.outputs;
      _cameras = res.cameras;
      _loadingDevices = false;
    });
  }

  Future<void> _toggleMicTest() async {
    if (_testingMic) {
      await _tester.stop();
      if (mounted) {
        setState(() {
          _testingMic = false;
          _micLevel = 0;
        });
      }
      return;
    }

    setState(() {
      _micError = null;
      _testingMic = true;
    });

    await _tester.start(
      voiceService: widget.controller.voiceService,
      onLevel: (lvl) {
        if (mounted) setState(() => _micLevel = lvl);
      },
      onError: (err) {
        if (mounted) {
          setState(() {
            _testingMic = false;
            _micLevel = 0;
            _micError = err;
          });
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final vs = widget.controller.voiceService;
    final audioPrefs = vs.prefs;
    final userPrefs = widget.controller.userPrefs;

    final selectedIn =
        _inputs.any((d) => d.deviceId == audioPrefs.inputDeviceId) ? audioPrefs.inputDeviceId : '';
    final selectedOut = _outputs.any((d) => d.deviceId == audioPrefs.outputDeviceId)
        ? audioPrefs.outputDeviceId
        : '';
    final selectedCam = _cameras.any((d) => d.deviceId == audioPrefs.videoDeviceId)
        ? audioPrefs.videoDeviceId
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: _DiscordPageTitle('Configurações de Voz')),
            IconButton(
              tooltip: 'Atualizar lista de dispositivos',
              onPressed: _loadDevices,
              icon: const Icon(Icons.refresh_rounded, size: 19, color: VoxColors.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Side-by-side Input & Output Device Dropdowns + Volume Sliders (Exact Discord Layout!)
        LayoutBuilder(
          builder: (ctx, constraints) {
            final twoCols = constraints.maxWidth >= 520;
            final inCol = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _DiscordFieldLabel('DISPOSITIVO DE ENTRADA'),
                const SizedBox(height: 8),
                _loadingDevices
                    ? const LinearProgressIndicator(minHeight: 3)
                    : DropdownButtonFormField<String>(
                        initialValue: selectedIn,
                        isExpanded: true,
                        dropdownColor: VoxColors.graphiteDeepest,
                        items: [
                          const DropdownMenuItem(value: '', child: Text('Default (Windows)')),
                          ..._inputs.map(
                            (d) => DropdownMenuItem(
                              value: d.deviceId,
                              child: Text(
                                d.label.isNotEmpty ? d.label : 'Microfone (${d.deviceId})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (val) async {
                          await vs.updateAudioPreferences(inputDeviceId: val, updateInput: true);
                          if (_testingMic) {
                            await _toggleMicTest();
                            await _toggleMicTest();
                          } else {
                            setState(() {});
                          }
                        },
                      ),
              ],
            );

            final outCol = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _DiscordFieldLabel('DISPOSITIVO DE SAÍDA'),
                const SizedBox(height: 8),
                _loadingDevices
                    ? const SizedBox(height: 44)
                    : DropdownButtonFormField<String>(
                        initialValue: selectedOut,
                        isExpanded: true,
                        dropdownColor: VoxColors.graphiteDeepest,
                        items: [
                          const DropdownMenuItem(value: '', child: Text('Default (Windows)')),
                          ..._outputs.map(
                            (d) => DropdownMenuItem(
                              value: d.deviceId,
                              child: Text(
                                d.label.isNotEmpty ? d.label : 'Saída (${d.deviceId})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (val) async {
                          await vs.updateAudioPreferences(outputDeviceId: val, updateOutput: true);
                          setState(() {});
                        },
                      ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(child: _DiscordFieldLabel('VOLUME DE SAÍDA')),
                    Text(
                      '${(audioPrefs.outputVolume * 100).round()}%',
                      style: const TextStyle(fontSize: 12, fontFamily: 'JetBrainsMono'),
                    ),
                  ],
                ),
                Slider(
                  value: audioPrefs.outputVolume,
                  min: 0.0,
                  max: 1.0,
                  activeColor: VoxColors.blurple,
                  onChanged: (v) async {
                    await vs.updateAudioPreferences(outputVolume: v);
                    setState(() {});
                  },
                ),
              ],
            );

            if (!twoCols) {
              return Column(children: [inCol, const SizedBox(height: 16), outCol]);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: inCol),
                const SizedBox(width: 20),
                Expanded(child: outCol),
              ],
            );
          },
        ),

        const SizedBox(height: 12),
        // Discord "TESTE DE MICROFONE — Vamos verificar" segmented bar!
        const _DiscordFieldLabel('TESTE DE MICROFONE'),
        const SizedBox(height: 4),
        const Text(
          'Problemas no microfone? Faça um teste e diga alguma coisa divertida — nós reproduziremos sua voz para você.',
          style: TextStyle(fontSize: 12.5, color: VoxColors.textSecondary),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _testingMic ? VoxColors.crimson : VoxColors.blurple,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
              ),
              onPressed: _toggleMicTest,
              child: Text(
                _testingMic ? 'Parar verificação' : 'Vamos verificar',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: SizedBox(
                height: 22,
                child: LayoutBuilder(
                  builder: (ctx, c) {
                    const bars = 36;
                    final activeCount = ((_micLevel / 100.0) * bars).round();
                    return Row(
                      children: List.generate(bars, (i) {
                        final lit = _testingMic && i < activeCount;
                        final barColor = i > 28
                            ? VoxColors.amber
                            : VoxColors.emerald;
                        return Expanded(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 1.3),
                            decoration: BoxDecoration(
                              color: lit ? barColor : VoxColors.graphiteSidebar,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        );
                      }),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
        if (_micError != null) ...[
          const SizedBox(height: 8),
          Text(_micError!, style: const TextStyle(color: VoxColors.crimson, fontSize: 12)),
        ],

        const SizedBox(height: 18),
        // 5-Second Multi-Robot WebRTC Diagnostic Launcher Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: VoxColors.emerald.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              const Icon(Icons.smart_toy_outlined, color: VoxColors.emerald, size: 22),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Diagnóstico de Conexão & Voz',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    Text(
                      'Verifica latência, pacotes RTP/UDP, perda, jitter e retorno do seu microfone em 5 segundos.',
                      style: TextStyle(fontSize: 12, color: VoxColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: VoxColors.emerald,
                  foregroundColor: VoxColors.ominiososBlack,
                ),
                onPressed: () {
                  _tester.stop();
                  Navigator.pop(context);
                  showNetworkBotTestDialog(context, widget.controller);
                },
                child: const Text('Iniciar Diagnóstico'),
              ),
            ],
          ),
        ),

        const _DiscordSectionDivider(),
        const _DiscordFieldLabel('MODO DE ENTRADA'),
        const SizedBox(height: 10),
        _DiscordRadioCard(
          selected: !userPrefs.defaultPttOnJoin,
          title: 'Atividade de Voz',
          subtitle: 'Transmite sua voz automaticamente quando você fala.',
          onTap: () =>
              widget.controller.updateUserPreferences((p) => p.defaultPttOnJoin = false),
        ),
        const SizedBox(height: 8),
        _DiscordRadioCard(
          selected: userPrefs.defaultPttOnJoin,
          title: 'Aperte para Falar (Push to Talk)',
          subtitle: 'Só transmite áudio enquanto você segura o botão de falar na chamada.',
          onTap: () => widget.controller.updateUserPreferences((p) => p.defaultPttOnJoin = true),
        ),

        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(child: _DiscordFieldLabel('SENSIBILIDADE DE ENTRADA')),
            Text(
              '${audioPrefs.vadThreshold}%',
              style: const TextStyle(fontSize: 12, fontFamily: 'JetBrainsMono'),
            ),
          ],
        ),
        Slider(
          value: audioPrefs.vadThreshold.toDouble(),
          min: 1,
          max: 45,
          divisions: 44,
          activeColor: VoxColors.emerald,
          onChanged: (v) async {
            await vs.updateAudioPreferences(vadThreshold: v.round());
            setState(() {});
          },
        ),

        const _DiscordSectionDivider(),
        const Text(
          'Configurações de Vídeo e Tela',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        const _DiscordFieldLabel('CÂMERA'),
        const SizedBox(height: 8),
        _loadingDevices
            ? const SizedBox.shrink()
            : DropdownButtonFormField<String>(
                initialValue: selectedCam,
                isExpanded: true,
                dropdownColor: VoxColors.graphiteDeepest,
                items: [
                  const DropdownMenuItem(value: '', child: Text('Câmera Padrão do Sistema')),
                  ..._cameras.map(
                    (d) => DropdownMenuItem(
                      value: d.deviceId,
                      child: Text(
                        d.label.isNotEmpty ? d.label : 'Câmera (${d.deviceId})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: (val) async {
                  await vs.updateAudioPreferences(videoDeviceId: val, updateVideo: true);
                  setState(() {});
                },
              ),
        const SizedBox(height: 14),
        _DiscordSwitchRow(
          title: 'Espelhar minha câmera na pré-visualização',
          subtitle: 'Apenas inverte sua própria prévia local sem inverter para os outros.',
          value: userPrefs.mirrorLocalCamera,
          onChanged: (v) =>
              widget.controller.updateUserPreferences((p) => p.mirrorLocalCamera = v),
        ),
        const SizedBox(height: 14),
        const _DiscordFieldLabel('QUALIDADE DE COMPARTILHAMENTO DE TELA'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 720, label: Text('720p')),
                ButtonSegment(value: 1080, label: Text('1080p')),
              ],
              selected: {userPrefs.defaultScreenHeight},
              onSelectionChanged: (s) => widget.controller
                  .updateUserPreferences((p) => p.defaultScreenHeight = s.first),
            ),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 30, label: Text('30 FPS')),
                ButtonSegment(value: 60, label: Text('60 FPS')),
              ],
              selected: {userPrefs.defaultScreenFps},
              onSelectionChanged: (s) =>
                  widget.controller.updateUserPreferences((p) => p.defaultScreenFps = s.first),
            ),
          ],
        ),

        const _DiscordSectionDivider(),
        const _DiscordFieldLabel('PROCESSAMENTO AVANÇADO DE VOZ'),
        const SizedBox(height: 10),
        _DiscordSwitchRow(
          title: 'Supressão de Ruído',
          subtitle: 'Remove ruídos de fundo como teclado mecânico, ventilador e cliques.',
          value: audioPrefs.noiseSuppression,
          onChanged: (v) async {
            await vs.updateAudioPreferences(noiseSuppression: v);
            setState(() {});
          },
        ),
        const SizedBox(height: 12),
        _DiscordSwitchRow(
          title: 'Cancelamento de Eco',
          subtitle: 'Impede que o som dos seus amigos volte pelo seu microfone.',
          value: audioPrefs.echoCancellation,
          onChanged: (v) async {
            await vs.updateAudioPreferences(echoCancellation: v);
            setState(() {});
          },
        ),
        const SizedBox(height: 12),
        _DiscordSwitchRow(
          title: 'Controle Automático de Ganho',
          subtitle: 'Nivela automaticamente o volume do seu microfone.',
          value: audioPrefs.autoGainControl,
          onChanged: (v) async {
            await vs.updateAudioPreferences(autoGainControl: v);
            setState(() {});
          },
        ),
        const SizedBox(height: 12),
        _DiscordSwitchRow(
          title: 'Entrar nos canais de voz sempre silenciado',
          subtitle: 'Inicia toda nova chamada com o microfone mutado por segurança.',
          value: userPrefs.joinMutedByDefault,
          onChanged: (v) =>
              widget.controller.updateUserPreferences((p) => p.joinMutedByDefault = v),
        ),
      ],
    );
  }
}

// =============================================================================
// REUSABLE DISCORD DESIGN SYSTEM ATOMS
// =============================================================================
class _NavGroupHeader extends StatelessWidget {
  const _NavGroupHeader(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: VoxColors.textMuted,
          letterSpacing: 0.35,
        ),
      ),
    );
  }
}

class _DiscordPageTitle extends StatelessWidget {
  const _DiscordPageTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        color: VoxColors.textPrimary,
      ),
    );
  }
}

class _DiscordFieldLabel extends StatelessWidget {
  const _DiscordFieldLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: VoxColors.textSecondary,
        letterSpacing: 0.3,
      ),
    );
  }
}

class _DiscordSectionDivider extends StatelessWidget {
  const _DiscordSectionDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Divider(height: 1, color: VoxColors.graphiteBorder),
    );
  }
}

class _DiscordUnderlineTabs extends StatelessWidget {
  const _DiscordUnderlineTabs({
    required this.tabs,
    required this.selectedIndex,
    required this.onChanged,
  });

  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: VoxColors.graphiteBorder, width: 1)),
      ),
      child: Row(
        children: [
          for (int i = 0; i < tabs.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 28),
              child: InkWell(
                onTap: () => onChanged(i),
                child: Container(
                  padding: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: selectedIndex == i ? VoxColors.blurple : Colors.transparent,
                        width: 2.2,
                      ),
                    ),
                  ),
                  child: Text(
                    tabs[i],
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: selectedIndex == i ? FontWeight.w600 : FontWeight.w500,
                      color: selectedIndex == i ? VoxColors.textPrimary : VoxColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DiscordPrimaryBtn extends StatelessWidget {
  const _DiscordPrimaryBtn({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: VoxColors.blurple,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      onPressed: onTap,
      child: Text(
        label,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _DiscordColorSwatch extends StatelessWidget {
  const _DiscordColorSwatch({
    required this.hex,
    required this.selected,
    required this.onTap,
    this.size = 30,
  });

  final String hex;
  final bool selected;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: VoxColors.fromHex(hex),
          borderRadius: BorderRadius.circular(6),
          border: selected
              ? Border.all(color: Colors.white, width: 2.2)
              : Border.all(color: Colors.white12),
        ),
        child: selected ? const Icon(Icons.check_rounded, size: 15, color: Colors.white) : null,
      ),
    );
  }
}

class _DiscordAccountFieldRow extends StatelessWidget {
  const _DiscordAccountFieldRow({
    required this.label,
    required this.value,
    required this.actionLabel,
    this.onAction,
    this.inlineLinkLabel,
    this.onInlineLink,
  });

  final String label;
  final String value;
  final String actionLabel;
  final VoidCallback? onAction;
  final String? inlineLinkLabel;
  final VoidCallback? onInlineLink;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: VoxColors.textSecondary,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14.5, color: VoxColors.textPrimary),
                    ),
                  ),
                  if (inlineLinkLabel != null && onInlineLink != null) ...[
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: onInlineLink,
                      child: Text(
                        inlineLinkLabel!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF00A8FC),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(
            backgroundColor: const Color(0xFF4E5058),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          ),
          onPressed: onAction,
          child: Text(
            actionLabel,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}

class _DiscordSwitchRow extends StatelessWidget {
  const _DiscordSwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: VoxColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: VoxColors.textSecondary,
                  height: 1.38,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Switch(
          value: value,
          activeTrackColor: const Color(0xFF23A55A),
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _DiscordRadioCard extends StatelessWidget {
  const _DiscordRadioCard({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? VoxColors.graphiteElevated : VoxColors.graphiteSidebar,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                size: 20,
                color: selected ? VoxColors.textPrimary : VoxColors.textMuted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: VoxColors.textSecondary),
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
}

class _EscCloseButton extends StatelessWidget {
  const _EscCloseButton({required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: onClose,
          borderRadius: BorderRadius.circular(99),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: VoxColors.textMuted, width: 1.8),
            ),
            child: const Icon(Icons.close_rounded, size: 18, color: VoxColors.textSecondary),
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'ESC',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: VoxColors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _DiscordThemeTile extends StatelessWidget {
  const _DiscordThemeTile({
    required this.label,
    required this.hex,
    required this.onTap,
  });

  final String label;
  final String hex;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            width: 52,
            height: 46,
            decoration: BoxDecoration(
              color: VoxColors.fromHex(hex),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white24, width: 1.5),
            ),
            alignment: Alignment.topRight,
            padding: const EdgeInsets.all(5),
            child: const Icon(Icons.colorize_rounded, size: 14, color: Colors.white),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: VoxColors.textSecondary),
        ),
      ],
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({required this.message, required this.isError});
  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? VoxColors.crimson : VoxColors.emerald;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        message,
        style: const TextStyle(fontSize: 13, color: VoxColors.textPrimary),
      ),
    );
  }
}
