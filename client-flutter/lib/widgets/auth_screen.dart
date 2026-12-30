import 'package:flutter/material.dart';
import '../core/config.dart';
import '../core/security.dart';
import '../core/theme.dart';
import '../state/app_controller.dart';
import 'account_dialogs.dart';
import 'common_widgets.dart';
import 'ominiosos_branding.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.controller});
  final AppController controller;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegister = false;
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _handleCtrl = TextEditingController();
  final _passFocusNode = FocusNode();
  String _selectedColor = VoxColors.rolePalette.first;
  String? _localError;
  String? _syncedPendingUserId;

  @override
  void initState() {
    super.initState();
    _syncPendingReauthIfNeeded(requestFocus: false);
  }

  @override
  void didUpdateWidget(covariant AuthScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPendingReauthIfNeeded(requestFocus: true);
  }

  void _syncPendingReauthIfNeeded({required bool requestFocus}) {
    final pending = widget.controller.pendingReauthAccount;
    if (pending != null && pending.user.id != _syncedPendingUserId) {
      _syncedPendingUserId = pending.user.id;
      _isRegister = false;
      _emailCtrl.text = pending.loginIdentifier;
      _passCtrl.clear();
      if (requestFocus) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _passFocusNode.requestFocus();
        });
      }
    } else if (pending == null) {
      _syncedPendingUserId = null;
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _nameCtrl.dispose();
    _handleCtrl.dispose();
    _passFocusNode.dispose();
    super.dispose();
  }

  Future<void> _onTapSavedAccount(SavedAccount acc) async {
    setState(() => _localError = null);

    if (!acc.hasActiveSession) {
      setState(() {
        _isRegister = false;
        _syncedPendingUserId = acc.user.id;
        _emailCtrl.text = acc.loginIdentifier;
        _passCtrl.clear();
      });
      widget.controller.selectAccountForPasswordLogin(acc);
      _passFocusNode.requestFocus();
      return;
    }

    final result = await widget.controller.switchToSavedAccount(acc);
    if (!mounted) return;

    if (result == SavedAccountSwitchResult.needsPassword) {
      setState(() {
        _isRegister = false;
        _syncedPendingUserId = acc.user.id;
        _emailCtrl.text = acc.loginIdentifier;
        _passCtrl.clear();
      });
      _passFocusNode.requestFocus();
    }
  }

  Future<void> _confirmForgetSavedAccount(SavedAccount acc) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VoxColors.graphiteSidebar,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: VoxColors.graphiteBorder),
        ),
        title: const Text(
          'Apagar rastros desta identidade?',
          style: TextStyle(fontFamily: 'Raleway', fontWeight: FontWeight.w800, fontSize: 17),
        ),
        content: Text(
          'Remove ${acc.user.displayName} (@${acc.user.handle}) do acesso rápido deste terminal. Seu pacto continua intacto nos arquivos da Ominiosos.',
          style: const TextStyle(fontSize: 13, color: VoxColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: VoxColors.crimson,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Queimar registro local'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      if (_syncedPendingUserId == acc.user.id) {
        _emailCtrl.clear();
        _passCtrl.clear();
      }
      await widget.controller.forgetSavedAccount(acc.user.id);
      if (mounted) setState(() {});
    }
  }

  Future<void> _submit() async {
    setState(() => _localError = null);
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    final minPassLen = _isRegister ? 8 : 6;
    if (email.isEmpty || pass.length < minPassLen) {
      setState(() => _localError = _isRegister
          ? 'O RH Oculto exige um e-mail válido e senha com 8+ caracteres.'
          : 'Informe seu e-mail (ou @iniciado) e sua senha secreta.');
      return;
    }
    try {
      if (_isRegister) {
        await widget.controller.register(
          email: email,
          password: pass,
          displayName: _nameCtrl.text.trim(),
          handle: _handleCtrl.text.trim(),
          avatarColor: _selectedColor,
        );
      } else {
        await widget.controller.login(email, pass);
      }
    } catch (e) {
      if (mounted) setState(() => _localError = SecuritySanitizer.redact(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;
    final saved = widget.controller.savedAccounts;
    final selectedReauth = widget.controller.pendingReauthAccount;
    final activeError = _localError ?? widget.controller.errorMessage;

    return Scaffold(
      backgroundColor: VoxColors.ominiososBlack,
      body: OminiososTopographicBackdrop(
        lineOpacity: 0.075,
        showCornerRings: !wide,
        child: Row(
          children: [
            if (wide)
              Expanded(
                flex: 5,
                child: Container(
                  decoration: BoxDecoration(
                    color: VoxColors.ominiososBlack,
                    border: Border(right: BorderSide(color: VoxColors.graphiteBorder)),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const Positioned(
                        right: -95,
                        top: -95,
                        child: IgnorePointer(
                          child: OminiososHypnoRings(size: 270, opacity: 0.92),
                        ),
                      ),
                      const Positioned(
                        left: -70,
                        bottom: -70,
                        child: IgnorePointer(
                          child: OminiososHypnoRings(size: 190, opacity: 0.25),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 42),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0.0, end: 1.0),
                          duration: const Duration(milliseconds: 520),
                          curve: Curves.easeOutExpo,
                          builder: (context, t, child) => Opacity(
                            opacity: t,
                            child: Transform.translate(
                              offset: Offset((1.0 - t) * -18.0, 0),
                              child: child,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const OminiososWordmark(fontSize: 15, showSubtitle: true),
                              const Spacer(),
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 38, vertical: 34),
                                  decoration: BoxDecoration(
                                    color: VoxColors.graphiteSidebar.withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: VoxColors.ominiososGold.withValues(alpha: 0.32),
                                    ),
                                  ),
                                  child: const OminiososWordmark(
                                    stacked: true,
                                    fontSize: 28,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: VoxColors.ominiososGold,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'REDE SECRETA • OMINIOSOS',
                                  style: TextStyle(
                                    color: VoxColors.ominiososBlack,
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Sussurros.',
                                style: TextStyle(
                                  fontFamily: 'Raleway',
                                  fontWeight: FontWeight.w900,
                                  fontSize: 40,
                                  color: VoxColors.ominiososCream,
                                  letterSpacing: -0.6,
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Comunidades privadas, chamadas de voz e vídeo WebRTC P2P de ultrabaixa latência, modos Mesa e Quadro colaborativo ao vivo, compartilhamento de tela e chat em tempo real da Ominiosos.',
                                style: TextStyle(
                                  color: VoxColors.textSecondary,
                                  fontSize: 14.5,
                                  height: 1.55,
                                ),
                              ),
                              const SizedBox(height: 20),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: const [
                                  _LoreChip('Voz WebRTC P2P Direta'),
                                  _LoreChip('Salas em Grade, Mesa & Quadro'),
                                  _LoreChip('Radar de Amigos Ao Vivo'),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              flex: 4,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0.0, end: 1.0),
                    duration: const Duration(milliseconds: 560),
                    curve: Curves.easeOutExpo,
                    builder: (context, t, child) => Opacity(
                      opacity: t,
                      child: Transform.translate(
                        offset: Offset(0, (1.0 - t) * 18.0),
                        child: child,
                      ),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 450),
                      child: Container(
                      padding: const EdgeInsets.all(28),
                      decoration: BoxDecoration(
                        color: VoxColors.graphiteSidebar,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: VoxColors.graphiteBorder),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.65),
                            blurRadius: 36,
                            offset: const Offset(0, 16),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment:
                                wide ? MainAxisAlignment.end : MainAxisAlignment.spaceBetween,
                            children: [
                              if (!wide) const OminiososMonogram(height: 22),
                              InkWell(
                                borderRadius: BorderRadius.circular(99),
                                onTap: () => showServerConfigDialog(
                                  context,
                                  onSaved: () => setState(() {}),
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: VoxColors.graphiteDeepest,
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(color: VoxColors.graphiteBorder),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.visibility_outlined,
                                          size: 13, color: VoxColors.blurple),
                                      const SizedBox(width: 6),
                                      Text(
                                        VoxConfig.apiBaseUrl.replaceFirst(RegExp(r'^https?://'), ''),
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontFamily: 'JetBrainsMono',
                                          color: VoxColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          if (!wide) ...[
                            const Center(
                              child: OminiososWordmark(stacked: true, fontSize: 20),
                            ),
                            const SizedBox(height: 14),
                          ],
                          Text(
                            _isRegister ? 'Assinar Pacto de Iniciação' : 'Identifique-se no Santuário',
                            style: Theme.of(context).textTheme.headlineSmall,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _isRegister
                                ? 'Preencha sua ficha cadastral. Sua alma permanece sua (consulte cláusula 13).'
                                : (saved.isNotEmpty
                                    ? 'Selecione uma credencial registrada ou autentique-se abaixo.'
                                    : 'Insira suas credenciais para acessar as câmaras da meia-noite.'),
                            style: Theme.of(context).textTheme.bodySmall,
                            textAlign: TextAlign.center,
                          ),

                          if (saved.isNotEmpty && !_isRegister) ...[
                            const SizedBox(height: 20),
                            const Text(
                              'IDENTIDADES SALVAS NESTE TERMINAL',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'JetBrainsMono',
                                color: VoxColors.textMuted,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ...saved.map((acc) {
                              final isSelectedForPassword = selectedReauth?.user.id == acc.user.id;
                              final hasSession = acc.hasActiveSession;
                              final borderColor = isSelectedForPassword
                                  ? VoxColors.blurple
                                  : (hasSession
                                      ? VoxColors.ominiososGold.withValues(alpha: 0.45)
                                      : VoxColors.graphiteBorder);

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Material(
                                  color: isSelectedForPassword
                                      ? VoxColors.blurpleTint
                                      : VoxColors.graphiteDeepest,
                                  borderRadius: BorderRadius.circular(10),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: widget.controller.loading
                                        ? null
                                        : () => _onTapSavedAccount(acc),
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(11, 9, 4, 9),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: borderColor),
                                      ),
                                      child: Row(
                                        children: [
                                          AvatarWithStatus(
                                            name: acc.user.displayName,
                                            colorHex: acc.user.avatarColor,
                                            photoUrl: acc.user.photoUrl,
                                            avatarFrame: acc.user.avatarFrame,
                                            size: 36,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${acc.user.displayName} (@${acc.user.handle})',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  hasSession
                                                      ? 'Selo ativo • Entrar com 1 clique'
                                                      : (isSelectedForPassword
                                                          ? 'Selecionada • Digite a senha abaixo'
                                                          : 'Requer confirmação de senha'),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: hasSession
                                                        ? VoxColors.ominiososGold
                                                        : VoxColors.textSecondary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 9, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: hasSession
                                                  ? VoxColors.ominiososGold
                                                  : VoxColors.graphiteElevated,
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              hasSession
                                                  ? 'Entrar'
                                                  : (isSelectedForPassword ? 'Ativa' : 'Senha'),
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: hasSession
                                                    ? VoxColors.ominiososBlack
                                                    : VoxColors.textPrimary,
                                              ),
                                            ),
                                          ),
                                          Tooltip(
                                            message: 'Apagar registro local',
                                            child: IconButton(
                                              visualDensity: VisualDensity.compact,
                                              splashRadius: 16,
                                              onPressed: widget.controller.loading
                                                  ? null
                                                  : () => _confirmForgetSavedAccount(acc),
                                              icon: const Icon(
                                                Icons.close_rounded,
                                                size: 16,
                                                color: VoxColors.textMuted,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                children: [
                                  const Expanded(child: Divider()),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    child: Text(
                                      selectedReauth != null
                                          ? 'SENHA DE @${selectedReauth.user.handle.toUpperCase()}'
                                          : 'OU CREDENCIAL MANUAL',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        fontFamily: 'JetBrainsMono',
                                        color: selectedReauth != null
                                            ? VoxColors.blurple
                                            : VoxColors.textMuted,
                                      ),
                                    ),
                                  ),
                                  const Expanded(child: Divider()),
                                ],
                              ),
                            ),
                          ] else
                            const SizedBox(height: 22),

                          if (_isRegister) ...[
                            TextField(
                              controller: _nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Codinome público',
                                hintText: 'Ex.: Leruya',
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _handleCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Identificador (@iniciado)',
                                hintText: 'Ex.: leruya',
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Cor do seu brasão',
                              style: TextStyle(fontSize: 12, color: VoxColors.textSecondary),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: VoxColors.rolePalette.map((hex) {
                                final selected = hex == _selectedColor;
                                return InkWell(
                                  onTap: () => setState(() => _selectedColor = hex),
                                  child: Container(
                                    width: 26,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: VoxColors.fromHex(hex),
                                      shape: BoxShape.circle,
                                      border: selected
                                          ? Border.all(color: VoxColors.ominiososCream, width: 2.5)
                                          : null,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 14),
                          ],
                          TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            onChanged: (_) {
                              if (widget.controller.pendingReauthAccount != null) {
                                widget.controller.selectAccountForPasswordLogin(null);
                              }
                            },
                            decoration: InputDecoration(
                              labelText: _isRegister ? 'E-mail de contato mortal' : 'E-mail ou @iniciado',
                              hintText: _isRegister ? 'voce@culto.org' : 'voce@culto.org ou @leruya',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _passCtrl,
                            focusNode: _passFocusNode,
                            obscureText: true,
                            onSubmitted: (_) => _submit(),
                            decoration: const InputDecoration(
                              labelText: 'Palavra-passe',
                              hintText: '••••••••',
                            ),
                          ),
                          if (activeError != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: selectedReauth != null && _localError == null
                                    ? VoxColors.blurpleTint
                                    : VoxColors.crimsonSoft,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: selectedReauth != null && _localError == null
                                      ? VoxColors.blurple.withValues(alpha: 0.55)
                                      : VoxColors.crimson.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                activeError,
                                style: const TextStyle(color: VoxColors.textPrimary, fontSize: 12),
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          ElevatedButton(
                            onPressed: widget.controller.loading ? null : _submit,
                            child: widget.controller.loading
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: VoxColors.onAccent,
                                    ),
                                  )
                                : Text(
                                    _isRegister
                                        ? 'Selar Pacto e Entrar'
                                        : (selectedReauth != null
                                            ? 'Acessar como ${selectedReauth.user.displayName}'
                                            : 'Adentrar Sussurros'),
                                  ),
                          ),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: () {
                              widget.controller.selectAccountForPasswordLogin(null);
                              setState(() {
                                _isRegister = !_isRegister;
                                _localError = null;
                              });
                            },
                            child: Text(
                              _isRegister
                                  ? 'Já possui credencial? Fazer login'
                                  : 'Ainda não foi iniciado? Solicitar ingresso',
                              style: const TextStyle(color: VoxColors.textSecondary),
                            ),
                          ),
                        ],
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
    );
  }
}

class _LoreChip extends StatelessWidget {
  const _LoreChip(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: VoxColors.graphiteSidebar,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: VoxColors.ominiososGold.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: VoxColors.ominiososGold,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          fontFamily: 'JetBrainsMono',
        ),
      ),
    );
  }
}
