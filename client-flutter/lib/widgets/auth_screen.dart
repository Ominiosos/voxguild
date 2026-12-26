import 'package:flutter/material.dart';
import '../core/config.dart';
import '../core/security.dart';
import '../core/theme.dart';
import '../state/app_controller.dart';
import 'account_dialogs.dart';
import 'common_widgets.dart';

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
          'Remover conta salva deste PC?',
          style: TextStyle(fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w700, fontSize: 17),
        ),
        content: Text(
          'Isso apenas remove ${acc.user.displayName} (@${acc.user.handle}) da lista de acesso rápido deste computador. Sua conta continuará existindo normalmente.',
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
            child: const Text('Remover da lista'),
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
          ? 'Informe um e-mail válido e senha forte com 8+ caracteres.'
          : 'Informe seu e-mail (ou @usuário) e sua senha.');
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
      backgroundColor: VoxColors.graphiteDeepest,
      body: Row(
        children: [
          if (wide)
            Expanded(
              flex: 5,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset('assets/images/auth_hero.jpg', fit: BoxFit.cover),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          VoxColors.graphiteDeepest.withValues(alpha: 0.45),
                          VoxColors.graphiteDeepest.withValues(alpha: 0.92),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(42),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child:
                              Image.asset('assets/images/voxguild_logo.jpg', width: 64, height: 64),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'VoxGuild',
                          style: Theme.of(context).textTheme.displaySmall?.copyWith(fontSize: 40),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Servidores personalizados, chat em tempo real em Elixir e salas de voz WebRTC em Go para Android, iOS e PC.',
                          style:
                              TextStyle(color: VoxColors.textSecondary, fontSize: 16, height: 1.5),
                        ),
                        const SizedBox(height: 20),
                        Wrap(
                          spacing: 8,
                          children: const [
                            _TechChip('Elixir + Phoenix'),
                            _TechChip('Go pion/webrtc'),
                            _TechChip('Flutter Native'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            flex: 4,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: VoxColors.graphiteSidebar,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: VoxColors.graphiteBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: InkWell(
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
                                  Icon(Icons.dns_rounded, size: 13, color: VoxColors.blurple),
                                  const SizedBox(width: 6),
                                  Text(
                                    VoxConfig.apiBaseUrl.replaceFirst(RegExp(r'^https?://'), ''),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontFamily: 'JetBrainsMono',
                                      color: VoxColors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.edit_rounded,
                                      size: 12, color: VoxColors.textMuted),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (!wide) ...[
                          Center(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.asset('assets/images/voxguild_logo.jpg',
                                  width: 56, height: 56),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        Text(
                          _isRegister ? 'Criar conta no VoxGuild' : 'Bem-vindo de volta',
                          style: Theme.of(context).textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _isRegister
                              ? 'Configure seu perfil para entrar em servidores e salas de voz.'
                              : (saved.isNotEmpty
                                  ? 'Clique em uma conta salva para entrar ou faça login abaixo.'
                                  : 'Entre com sua conta para se conectar à comunidade.'),
                          style: Theme.of(context).textTheme.bodySmall,
                          textAlign: TextAlign.center,
                        ),

                        // Prominent Saved Accounts Picker (above form so 1-click entry is effortless)
                        if (saved.isNotEmpty && !_isRegister) ...[
                          const SizedBox(height: 20),
                          const Text(
                            'CONTAS SALVAS NESTE PC',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'JetBrainsMono',
                              color: VoxColors.textMuted,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...saved.map((acc) {
                            final isSelectedForPassword = selectedReauth?.user.id == acc.user.id;
                            final hasSession = acc.hasActiveSession;
                            final borderColor = isSelectedForPassword
                                ? VoxColors.blurple
                                : (hasSession
                                    ? VoxColors.emerald.withValues(alpha: 0.45)
                                    : VoxColors.graphiteBorder);

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Material(
                                color: isSelectedForPassword
                                    ? VoxColors.blurpleTint
                                    : VoxColors.graphiteDeepest,
                                borderRadius: BorderRadius.circular(12),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: widget.controller.loading
                                      ? null
                                      : () => _onTapSavedAccount(acc),
                                  child: Container(
                                    padding: const EdgeInsets.fromLTRB(11, 9, 4, 9),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: borderColor,
                                        width: isSelectedForPassword ? 1.6 : 1.0,
                                      ),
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
                                              Row(
                                                children: [
                                                  Icon(
                                                    hasSession
                                                        ? Icons.bolt_rounded
                                                        : Icons.key_rounded,
                                                    size: 12,
                                                    color: hasSession
                                                        ? VoxColors.emerald
                                                        : (isSelectedForPassword
                                                            ? VoxColors.blurple
                                                            : VoxColors.amber),
                                                  ),
                                                  const SizedBox(width: 3),
                                                  Expanded(
                                                    child: Text(
                                                      hasSession
                                                          ? 'Sessão ativa • Entrar com 1 clique'
                                                          : (isSelectedForPassword
                                                              ? 'Selecionada • Digite a senha abaixo'
                                                              : 'Clique para preencher e digitar senha'),
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        color: hasSession
                                                            ? VoxColors.emerald
                                                            : VoxColors.textSecondary,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: hasSession
                                                ? VoxColors.emeraldSoft
                                                : VoxColors.graphiteElevated,
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            hasSession
                                                ? 'Entrar'
                                                : (isSelectedForPassword ? 'Ativa' : 'Senha'),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: hasSession
                                                  ? VoxColors.emerald
                                                  : VoxColors.textPrimary,
                                            ),
                                          ),
                                        ),
                                        Tooltip(
                                          message: 'Remover conta salva deste PC',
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
                                        ? 'CONFIRMAR SENHA DE @${selectedReauth.user.handle.toUpperCase()}'
                                        : 'OU ENTRAR COM E-MAIL / SENHA',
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
                              labelText: 'Nome de exibição',
                              hintText: 'Ex.: Leruya',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _handleCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Usuário (@handle)',
                              hintText: 'Ex.: leruya',
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Cor do avatar',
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
                                        ? Border.all(color: Colors.white, width: 2.5)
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
                            labelText: _isRegister ? 'E-mail' : 'E-mail ou @usuário',
                            hintText: _isRegister ? 'voce@exemplo.com' : 'voce@exemplo.com ou @leruya',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _passCtrl,
                          focusNode: _passFocusNode,
                          obscureText: true,
                          onSubmitted: (_) => _submit(),
                          decoration: const InputDecoration(
                            labelText: 'Senha',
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
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : Text(
                                  _isRegister
                                      ? 'Criar conta'
                                      : (selectedReauth != null
                                          ? 'Entrar como ${selectedReauth.user.displayName}'
                                          : 'Entrar'),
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
                                ? 'Já tem conta? Entrar'
                                : 'Ainda não tem conta? Cadastre-se',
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
        ],
      ),
    );
  }
}

class _TechChip extends StatelessWidget {
  const _TechChip(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: VoxColors.blurpleTint,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: VoxColors.blurple.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: VoxColors.textPrimary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          fontFamily: 'JetBrainsMono',
        ),
      ),
    );
  }
}
