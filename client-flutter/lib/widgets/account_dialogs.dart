import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../services/update_service.dart';
import '../state/app_controller.dart';
import 'common_widgets.dart';

/// Spring-animated ("aquela tela que pula lá com animaçãozinha") confirmation dialog
/// when clicking Sair, offering: Cancelar, Trocar de Conta (with saved accounts!), or Sair mesmo.
Future<void> showLogoutOrSwitchAccountDialog(
  BuildContext context,
  AppController controller,
) async {
  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Confirmar saída',
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (ctx, _, __) => _LogoutSwitchDialog(controller: controller),
    transitionBuilder: (ctx, anim, _, child) {
      final bounce = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.78, end: 1.0).animate(bounce),
          child: child,
        ),
      );
    },
  );
}

class _LogoutSwitchDialog extends StatelessWidget {
  const _LogoutSwitchDialog({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final me = controller.currentUser;
    final otherAccounts = controller.savedAccounts
        .where((a) => a.user.id != me?.id)
        .toList();

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 440,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: VoxColors.graphiteBorder, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 36,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: VoxColors.crimsonSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.logout_rounded, color: VoxColors.crimson, size: 22),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sair ou Trocar de Conta?',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'SpaceGrotesk',
                            color: VoxColors.textPrimary,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Tem certeza que deseja encerrar sua sessão agora?',
                          style: TextStyle(fontSize: 12, color: VoxColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (me != null) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: VoxColors.graphiteDeepest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: VoxColors.graphiteBorder),
                  ),
                  child: Row(
                    children: [
                      AvatarWithStatus(
                        name: me.displayName,
                        colorHex: me.avatarColor,
                        photoUrl: me.photoUrl,
                        avatarFrame: me.avatarFrame,
                        size: 38,
                        status: me.status,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              me.displayName,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            Text(
                              '@${me.handle}${(!controller.isStreamerModeActive && me.email != null) ? ' • ${me.email}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: VoxColors.textMuted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: VoxColors.emeraldSoft,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: const Text(
                          'Ativa',
                          style: TextStyle(
                            color: VoxColors.emerald,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (otherAccounts.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'TROCAR RAPIDAMENTE PARA:',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'JetBrainsMono',
                    color: VoxColors.textMuted,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                ...otherAccounts.map(
                  (acc) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () async {
                        Navigator.pop(context);
                        await controller.switchToSavedAccount(acc);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: VoxColors.graphiteElevated,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            AvatarWithStatus(
                              name: acc.user.displayName,
                              colorHex: acc.user.avatarColor,
                              photoUrl: acc.user.photoUrl,
                              avatarFrame: acc.user.avatarFrame,
                              size: 30,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(acc.user.displayName,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600, fontSize: 13)),
                                  Text('@${acc.user.handle}',
                                      style: const TextStyle(
                                          color: VoxColors.textMuted, fontSize: 11)),
                                ],
                              ),
                            ),
                            Text(
                              acc.hasActiveSession ? 'Entrar' : 'Digitar senha',
                              style: TextStyle(
                                color: acc.hasActiveSession ? VoxColors.blurple : VoxColors.amber,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 20),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: VoxColors.textPrimary,
                  side: BorderSide(color: VoxColors.blurple),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () async {
                  Navigator.pop(context);
                  await controller.prepareSwitchToNewAccount();
                },
                icon: Icon(Icons.switch_account_rounded, size: 18, color: VoxColors.blurple),
                label: const Text('Trocar / Adicionar outra conta',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: VoxColors.textSecondary,
                        backgroundColor: VoxColors.graphiteElevated,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancelar', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: VoxColors.crimson,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () async {
                        Navigator.pop(context);
                        await controller.logout(revokeSession: true, removeSavedAccount: false);
                      },
                      icon: const Icon(Icons.logout_rounded, size: 17),
                      label: const Text('Sim, Sair'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Spring-animated Auto-Update & Friend Download Link Dialog.
Future<void> showUpdateAndShareDialog(
  BuildContext context,
  AppController controller, {
  ReleaseManifest? preloadedManifest,
}) async {
  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Atualizações e Download',
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, _, __) => _UpdateAndShareDialog(
      controller: controller,
      initialManifest: preloadedManifest,
    ),
    transitionBuilder: (ctx, anim, _, child) {
      final bounce = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.82, end: 1.0).animate(bounce),
          child: child,
        ),
      );
    },
  );
}

class _UpdateAndShareDialog extends StatefulWidget {
  const _UpdateAndShareDialog({required this.controller, this.initialManifest});
  final AppController controller;
  final ReleaseManifest? initialManifest;

  @override
  State<_UpdateAndShareDialog> createState() => _UpdateAndShareDialogState();
}

class _UpdateAndShareDialogState extends State<_UpdateAndShareDialog> {
  ReleaseManifest? _manifest;
  bool _checking = true;
  bool _updating = false;
  double _progress = 0.0;
  String _statusText = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialManifest != null) {
      _manifest = widget.initialManifest;
      _checking = false;
    } else {
      _check();
    }
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    final m = await UpdateService.checkLatest();
    if (!mounted) return;
    setState(() {
      _manifest = m;
      _checking = false;
    });
  }

  Future<void> _startUpdate() async {
    final m = _manifest;
    if (m == null) return;
    setState(() {
      _updating = true;
      _error = null;
      _progress = 0.02;
      _statusText = 'Iniciando download...';
    });
    try {
      await UpdateService.downloadAndInstallWindowsUpdate(
        manifest: m,
        onProgress: (pct, msg) {
          if (mounted) {
            setState(() {
              _progress = pct;
              _statusText = msg;
            });
          }
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _updating = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const portalUrl = VoxConfig.publicDownloadPortalUrl;
    final hasNewer = _manifest?.isNewerThanCurrent == true;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 480,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: VoxColors.graphiteBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: hasNewer ? VoxColors.emeraldSoft : VoxColors.blurpleTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      hasNewer ? Icons.system_update_alt_rounded : Icons.rocket_launch_rounded,
                      color: hasNewer ? VoxColors.emerald : VoxColors.blurple,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasNewer
                              ? 'Nova atualização disponível (v${_manifest!.version})!'
                              : 'Atualizações & Link para Amigos',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'SpaceGrotesk',
                          ),
                        ),
                        Text(
                          'Versão instalada: v${VoxConfig.appVersion} (build ${VoxConfig.appBuildNumber})',
                          style: const TextStyle(fontSize: 12, color: VoxColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (!_updating)
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: VoxColors.textSecondary),
                    ),
                ],
              ),
              const SizedBox(height: 18),

              if (_checking)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: CircularProgressIndicator(color: VoxColors.blurple)),
                )
              else if (_updating) ...[
                Text(_statusText, style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 10,
                    backgroundColor: VoxColors.graphiteDeepest,
                    valueColor: const AlwaysStoppedAnimation<Color>(VoxColors.emerald),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'O Sussurros fechará e reabrirá sozinho assim que terminar.',
                  style: TextStyle(fontSize: 11, color: VoxColors.textMuted),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: VoxColors.graphiteDeepest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: hasNewer ? VoxColors.emerald : VoxColors.graphiteBorder,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasNewer
                            ? 'Versão v${_manifest!.version} pronta para instalar'
                            : (_manifest?.available == true
                                ? 'Você já está na versão mais recente (v${_manifest!.version})!'
                                : 'Você está na v${VoxConfig.appVersion}.'),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: hasNewer ? VoxColors.emerald : VoxColors.textPrimary,
                        ),
                      ),
                      if (_manifest != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _manifest!.releaseNotes,
                          style: const TextStyle(fontSize: 12, color: VoxColors.textSecondary),
                        ),
                        if (_manifest!.hasValidSha256) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.verified_user_rounded,
                                  size: 13, color: VoxColors.emerald),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  'SHA-256: ${_manifest!.sha256.substring(0, 16)}…',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontFamily: 'JetBrainsMono',
                                    color: VoxColors.emerald,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                      if (hasNewer && Platform.isWindows) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: VoxColors.emerald),
                            onPressed: _startUpdate,
                            icon: const Icon(Icons.download_rounded, size: 18),
                            label: Text('Atualizar agora para v${_manifest!.version}'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 16),
                const Text(
                  'CONVIDAR AMIGO PARA BAIXAR O EXECUTÁVEL:',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'JetBrainsMono',
                    color: VoxColors.textMuted,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: VoxColors.graphiteDeepest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: VoxColors.graphiteBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.link_rounded, size: 18, color: VoxColors.blurple),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SelectableText(
                          portalUrl,
                          style: const TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 12,
                            color: VoxColors.textPrimary,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: portalUrl));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Link da página de download copiado!')),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 15),
                        label: const Text('Copiar'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Dica: use Tailscale, Radmin VPN ou Cloudflare Tunnel para compartilhar seu servidor com seu amigo fora da sua rede Wi-Fi.',
                  style: TextStyle(fontSize: 11, color: VoxColors.textMuted),
                ),
              ],

              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: VoxColors.crimson, fontSize: 12)),
              ],

              if (!_updating) ...[
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: _check,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Verificar novamente'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Fechar'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Dialog to change the backend server URL (for connecting to a friend's host / Tailscale / VPS).
Future<void> showServerConfigDialog(BuildContext context, {VoidCallback? onSaved}) async {
  final urlCtrl = TextEditingController(text: VoxConfig.apiBaseUrl);

  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Configurar Servidor',
    barrierColor: Colors.black.withValues(alpha: 0.7),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, __) => Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 420,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: VoxColors.graphiteBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Endereço do Servidor Sussurros (Ominiosos)',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'Raleway',
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Para testar no seu PC use http://localhost:4000. Para conectar no servidor de um amigo (Tailscale, Radmin VPN ou domínio), cole o endereço dele:',
                style: TextStyle(fontSize: 12, color: VoxColors.textMuted),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'URL do Servidor Elixir',
                  hintText: 'http://100.x.y.z:4000',
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => urlCtrl.text = 'http://localhost:4000',
                    child: const Text('Usar localhost'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancelar'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () async {
                      try {
                        await VoxConfig.setServerBaseUrl(urlCtrl.text);
                        onSaved?.call();
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text(e.toString())),
                          );
                        }
                      }
                    },
                    child: const Text('Salvar'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
    transitionBuilder: (ctx, anim, _, child) {
      final bounce = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(scale: Tween<double>(begin: 0.85, end: 1.0).animate(bounce), child: child),
      );
    },
  );
}
