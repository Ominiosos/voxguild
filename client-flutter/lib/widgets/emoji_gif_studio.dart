import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../core/config.dart';
import '../core/gif_studio.dart';
import '../core/security.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../state/app_controller.dart';

/// Opens the standalone Emoji & Animated GIF Creator Studio modal from chat or reaction bar.
Future<void> showEmojiGifStudioDialog(
  BuildContext context,
  AppController controller, {
  bool initialBannerMode = false,
  void Function(String uploadedUrl)? onApplyAsProfileBanner,
}) async {
  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fechar Estúdio de Emojis e GIFs',
    barrierColor: Colors.black.withValues(alpha: 0.75),
    transitionDuration: const Duration(milliseconds: 190),
    pageBuilder: (ctx, _, __) => Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 780,
          constraints: const BoxConstraints(maxHeight: 680),
          decoration: BoxDecoration(
            color: VoxColors.graphiteChat,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: VoxColors.graphiteBorder),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(22, 16, 14, 14),
                decoration: BoxDecoration(
                  color: VoxColors.graphiteSidebar,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                  border: Border(bottom: BorderSide(color: VoxColors.graphiteBorder)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome_motion_rounded, color: VoxColors.blurple, size: 22),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Estúdio de Emojis Personalizados & GIFs Animados',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'SpaceGrotesk',
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded, color: VoxColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: EmojiGifStudioPanel(
                    controller: controller,
                    initialBannerMode: initialBannerMode,
                    onApplyAsProfileBanner: onApplyAsProfileBanner != null
                        ? (url) {
                            onApplyAsProfileBanner(url);
                            Navigator.pop(ctx);
                          }
                        : null,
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

/// Interactive Popover for picking Custom Animated/Static Emojis, Unicode Emojis, or Saved GIFs
/// to either react to a message (`onPickReaction`) or send in chat (`onPickChatEmoji` / `onSendGifUrl`).
Future<void> showEmojiAndGifPickerDialog(
  BuildContext context,
  AppController controller, {
  void Function(String reactionToken)? onPickReaction,
  void Function(CustomEmojiAsset customEmoji)? onSendCustomEmojiInChat,
  void Function(String unicodeEmoji)? onInsertUnicodeInChat,
  void Function(String gifUrl)? onSendGifInChat,
}) async {
  int activeTab = 0; // 0 = Custom Emojis, 1 = Classic Emojis, 2 = GIFs
  const classicEmojis = [
    '🔥', '👍', '❤️', '😂', '🚀', '👀', '🎉', '💯', '⚡', '👑',
    '🎮', '💻', '🎧', '✨', '💀', '🤝', '🙏', '🤩', '🥳', '😎',
    '🫡', '💜', '💚', '💎', '🏆', '🇧🇷', '🍕', '☕', '💥', '✅',
  ];

  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Escolher Emoji ou GIF',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (ctx, _, __) => StatefulBuilder(
      builder: (ctx, setModalState) => ListenableBuilder(
        listenable: controller,
        builder: (ctx, _) {
          final customEmojis = controller.customEmojis;
          final customGifs = controller.customGifs;
          final isReactionMode = onPickReaction != null;

          return Center(
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: 430,
                height: 450,
                decoration: BoxDecoration(
                  color: VoxColors.graphiteSidebar,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: VoxColors.graphiteBorder),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.5),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Tabs header
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                      decoration: BoxDecoration(
                        color: VoxColors.graphiteDeepest,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                        border: Border(bottom: BorderSide(color: VoxColors.graphiteBorder)),
                      ),
                      child: Row(
                        children: [
                          _PickerTabChip(
                            label: 'Meus Emojis (${customEmojis.length})',
                            selected: activeTab == 0,
                            onTap: () => setModalState(() => activeTab = 0),
                          ),
                          const SizedBox(width: 6),
                          _PickerTabChip(
                            label: 'Clássicos',
                            selected: activeTab == 1,
                            onTap: () => setModalState(() => activeTab = 1),
                          ),
                          if (!isReactionMode) ...[
                            const SizedBox(width: 6),
                            _PickerTabChip(
                              label: 'GIFs (${customGifs.length})',
                              selected: activeTab == 2,
                              onTap: () => setModalState(() => activeTab = 2),
                            ),
                          ],
                          const Spacer(),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Criar novo Emoji ou GIF',
                            icon: Icon(Icons.add_circle_outline_rounded,
                                color: VoxColors.blurple, size: 20),
                            onPressed: () {
                              Navigator.pop(ctx);
                              showEmojiGifStudioDialog(
                                context,
                                controller,
                                initialBannerMode: activeTab == 2,
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    // Tab body
                    Expanded(
                      child: activeTab == 0
                          ? (customEmojis.isEmpty
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.emoji_emotions_outlined,
                                            size: 40, color: VoxColors.textMuted),
                                        const SizedBox(height: 10),
                                        const Text(
                                          'Você ainda não criou emojis personalizados.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              color: VoxColors.textSecondary, fontSize: 13),
                                        ),
                                        const SizedBox(height: 12),
                                        ElevatedButton.icon(
                                          onPressed: () {
                                            Navigator.pop(ctx);
                                            showEmojiGifStudioDialog(context, controller);
                                          },
                                          icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                                          label: const Text('Criar Emoji ou GIF Agora'),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : GridView.builder(
                                  padding: const EdgeInsets.all(14),
                                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                    maxCrossAxisExtent: 74,
                                    mainAxisSpacing: 8,
                                    crossAxisSpacing: 8,
                                    childAspectRatio: 0.85,
                                  ),
                                  itemCount: customEmojis.length,
                                  itemBuilder: (_, idx) {
                                    final item = customEmojis[idx];
                                    return Tooltip(
                                      message: ':${item.name}:',
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(10),
                                        onTap: () {
                                          Navigator.pop(ctx);
                                          if (onPickReaction != null) {
                                            onPickReaction(item.reactionToken);
                                          } else if (onSendCustomEmojiInChat != null) {
                                            onSendCustomEmojiInChat(item);
                                          }
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.all(6),
                                          decoration: BoxDecoration(
                                            color: VoxColors.graphiteElevated,
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(color: VoxColors.graphiteBorder),
                                          ),
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Expanded(
                                                child: Image.network(
                                                  VoxConfig.resolveMediaUrl(item.imageUrl),
                                                  fit: BoxFit.contain,
                                                  errorBuilder: (_, __, ___) => const Icon(
                                                    Icons.broken_image_outlined,
                                                    size: 20,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                ':${item.name}:',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 9.5,
                                                  color: VoxColors.textMuted,
                                                  fontFamily: 'JetBrainsMono',
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ))
                          : activeTab == 1
                              ? GridView.builder(
                                  padding: const EdgeInsets.all(14),
                                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                    maxCrossAxisExtent: 52,
                                    mainAxisSpacing: 6,
                                    crossAxisSpacing: 6,
                                  ),
                                  itemCount: classicEmojis.length,
                                  itemBuilder: (_, idx) {
                                    final e = classicEmojis[idx];
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () {
                                        Navigator.pop(ctx);
                                        if (onPickReaction != null) {
                                          onPickReaction(e);
                                        } else if (onInsertUnicodeInChat != null) {
                                          onInsertUnicodeInChat(e);
                                        }
                                      },
                                      child: Container(
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: VoxColors.graphiteElevated,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(e, style: const TextStyle(fontSize: 22)),
                                      ),
                                    );
                                  },
                                )
                              : (customGifs.isEmpty
                                  ? Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.gif_box_outlined,
                                              size: 42, color: VoxColors.textMuted),
                                          const SizedBox(height: 8),
                                          const Text(
                                            'Nenhum GIF salvo na sua galeria ainda.',
                                            style: TextStyle(
                                                color: VoxColors.textSecondary, fontSize: 13),
                                          ),
                                          const SizedBox(height: 12),
                                          ElevatedButton.icon(
                                            onPressed: () {
                                              Navigator.pop(ctx);
                                              showEmojiGifStudioDialog(
                                                context,
                                                controller,
                                                initialBannerMode: true,
                                              );
                                            },
                                            icon: const Icon(Icons.movie_creation_outlined,
                                                size: 16),
                                            label: const Text('Criar ou Importar GIF Animado'),
                                          ),
                                        ],
                                      ),
                                    )
                                  : GridView.builder(
                                      padding: const EdgeInsets.all(12),
                                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 2,
                                        mainAxisSpacing: 10,
                                        crossAxisSpacing: 10,
                                        childAspectRatio: 1.75,
                                      ),
                                      itemCount: customGifs.length,
                                      itemBuilder: (_, idx) {
                                        final g = customGifs[idx];
                                        return InkWell(
                                          borderRadius: BorderRadius.circular(10),
                                          onTap: () {
                                            Navigator.pop(ctx);
                                            onSendGifInChat?.call(g.rawFilename);
                                          },
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(10),
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                Image.network(
                                                  VoxConfig.resolveMediaUrl(g.imageUrl),
                                                  fit: BoxFit.cover,
                                                ),
                                                Positioned(
                                                  right: 6,
                                                  top: 6,
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(
                                                        horizontal: 5, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black.withValues(alpha: 0.7),
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: const Text(
                                                      'GIF',
                                                      style: TextStyle(
                                                        fontSize: 9,
                                                        fontWeight: FontWeight.w800,
                                                        color: Colors.white,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    )),
                    ),

                    // Bottom studio shortcut
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: VoxColors.graphiteDeepest,
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                      ),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Crie seus próprios GIFs animados e emojis de reação!',
                              style: TextStyle(fontSize: 11, color: VoxColors.textMuted),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              showEmojiGifStudioDialog(context, controller);
                            },
                            icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                            label: const Text('Abrir Estúdio', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _PickerTabChip extends StatelessWidget {
  const _PickerTabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? VoxColors.blurpleTint : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? VoxColors.blurple : VoxColors.graphiteBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? VoxColors.textPrimary : VoxColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Reusable Studio Panel embedded in User Settings AND standalone Studio Modal.
class EmojiGifStudioPanel extends StatefulWidget {
  const EmojiGifStudioPanel({
    super.key,
    required this.controller,
    this.initialBannerMode = false,
    this.onApplyAsProfileBanner,
  });

  final AppController controller;
  final bool initialBannerMode;
  final void Function(String uploadedUrl)? onApplyAsProfileBanner;

  @override
  State<EmojiGifStudioPanel> createState() => _EmojiGifStudioPanelState();
}

class _EmojiGifStudioPanelState extends State<EmojiGifStudioPanel>
    with SingleTickerProviderStateMixin {
  late AnimationController _animCtrl;
  late bool _isBannerMode;
  final _textCtrl = TextEditingController(text: 'GG');
  final _nameCtrl = TextEditingController(text: 'gg_neon');
  String _primaryHex = '#5865F2';
  String _secondaryHex = '#00B0F4';
  GifAnimPreset _preset = GifAnimPreset.neonPulse;
  bool _shareWithCurrentServer = true;
  bool _generating = false;

  // File import state
  final _importNameCtrl = TextEditingController();
  Uint8List? _importedBytes;
  String? _importedFilename;
  String _importKind = 'EMOJI';
  bool _uploadingImport = false;

  String? _statusMsg;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _isBannerMode = widget.initialBannerMode;
    if (_isBannerMode) {
      _textCtrl.text = widget.controller.currentUser?.displayName.toUpperCase() ?? 'VOXGUILD';
      _nameCtrl.text = 'banner_animado';
      _preset = GifAnimPreset.auroraWave;
    }
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _textCtrl.dispose();
    _nameCtrl.dispose();
    _importNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _generateAndSave({bool applyAsProfileBanner = false}) async {
    if (_generating) return;
    final cleanName = _nameCtrl.text.trim();
    if (cleanName.length < 2) {
      setState(() {
        _statusIsError = true;
        _statusMsg = 'Escolha um nome curto (mínimo 2 letras, ex.: hype_br).';
      });
      return;
    }

    setState(() {
      _generating = true;
      _statusMsg = null;
    });

    try {
      final pColor = VoxColors.fromHex(_primaryHex);
      final sColor = VoxColors.fromHex(_secondaryHex);

      final Uint8List gifBytes;
      if (_isBannerMode) {
        gifBytes = await GifStudioGenerator.generateAnimatedBannerGif(
          text: _textCtrl.text,
          primaryColor: pColor,
          secondaryColor: sColor,
          preset: _preset,
        );
      } else {
        gifBytes = await GifStudioGenerator.generateAnimatedEmojiGif(
          text: _textCtrl.text,
          primaryColor: pColor,
          secondaryColor: sColor,
          preset: _preset,
        );
      }

      final srvId =
          (_shareWithCurrentServer && widget.controller.selectedServer != null)
              ? widget.controller.selectedServer!.id
              : null;

      final created = await widget.controller.uploadAndCreateCustomAsset(
        bytes: gifBytes,
        filename: '$cleanName.gif',
        name: cleanName,
        kind: _isBannerMode ? 'GIF' : 'EMOJI',
        serverId: srvId,
      );

      if (applyAsProfileBanner) {
        if (widget.onApplyAsProfileBanner != null) {
          widget.onApplyAsProfileBanner!(created.rawFilename);
          return;
        }
        await widget.controller.updateProfile(bannerUrl: created.rawFilename);
      }

      if (!mounted) return;
      setState(() {
        _statusIsError = false;
        _statusMsg = applyAsProfileBanner
            ? 'GIF animado gerado e aplicado como Banner do seu perfil!'
            : (_isBannerMode
                ? 'GIF animado ":${created.name}:" criado e salvo na sua galeria!'
                : 'Emoji animado ":${created.name}:" criado e já disponível nas suas reações!');
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMsg = SecuritySanitizer.redact(e);
      });
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _pickFileToImport() async {
    final picked = await pickRawAnimatedOrStaticMedia();
    if (picked == null || !mounted) return;
    final baseName = picked.filename
        .replaceAll(RegExp(r'\.[^.]+$'), '')
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
    setState(() {
      _importedBytes = picked.bytes;
      _importedFilename = picked.filename;
      if (_importNameCtrl.text.trim().isEmpty) {
        _importNameCtrl.text = baseName.length >= 2 ? baseName : 'meu_gif';
      }
      if (picked.filename.toLowerCase().endsWith('.gif')) {
        // Keep user choice, default to EMOJI or GIF
      }
    });
  }

  Future<void> _uploadImportedAsset() async {
    if (_uploadingImport || _importedBytes == null || _importedFilename == null) return;
    final name = _importNameCtrl.text.trim();
    if (name.length < 2) {
      setState(() {
        _statusIsError = true;
        _statusMsg = 'Informe um nome curto para o emoji ou GIF importado.';
      });
      return;
    }

    setState(() {
      _uploadingImport = true;
      _statusMsg = null;
    });

    try {
      final srvId =
          (_shareWithCurrentServer && widget.controller.selectedServer != null)
              ? widget.controller.selectedServer!.id
              : null;

      final created = await widget.controller.uploadAndCreateCustomAsset(
        bytes: _importedBytes!,
        filename: _importedFilename!,
        name: name,
        kind: _importKind,
        serverId: srvId,
      );

      if (!mounted) return;
      setState(() {
        _importedBytes = null;
        _importedFilename = null;
        _importNameCtrl.clear();
        _statusIsError = false;
        _statusMsg =
            'Arquivo ":${created.name}:" salvo com sucesso${created.isAnimated ? ' (GIF animado preservado!)' : ''}!';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMsg = SecuritySanitizer.redact(e);
      });
    } finally {
      if (mounted) setState(() => _uploadingImport = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final assets = widget.controller.customAssets;
    final srv = widget.controller.selectedServer;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Live Animated GIF89a Creator
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: VoxColors.graphiteBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'CRIAR EMOJI OU GIF ANIMADO NA HORA (.GIF REAL)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'JetBrainsMono',
                        color: VoxColors.textSecondary,
                      ),
                    ),
                  ),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: false,
                        icon: Icon(Icons.add_reaction_outlined, size: 15),
                        label: Text('Emoji de Reação'),
                      ),
                      ButtonSegment(
                        value: true,
                        icon: Icon(Icons.gif_box_outlined, size: 15),
                        label: Text('GIF / Capa Animada'),
                      ),
                    ],
                    selected: {_isBannerMode},
                    onSelectionChanged: (s) => setState(() {
                      _isBannerMode = s.first;
                      if (_isBannerMode && _textCtrl.text == 'GG') {
                        _textCtrl.text =
                            widget.controller.currentUser?.displayName.toUpperCase() ?? 'VOXGUILD';
                        _nameCtrl.text = 'capa_animada';
                      } else if (!_isBannerMode && _textCtrl.text.length > 5) {
                        _textCtrl.text = 'GG';
                        _nameCtrl.text = 'gg_neon';
                      }
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 20,
                runSpacing: 16,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Live Animated Preview Canvas
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: VoxColors.graphiteDeepest,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: VoxColors.graphiteBorder),
                    ),
                    child: Column(
                      children: [
                        AnimatedBuilder(
                          animation: _animCtrl,
                          builder: (_, __) => ClipRRect(
                            borderRadius: BorderRadius.circular(_isBannerMode ? 10 : 16),
                            child: CustomPaint(
                              size: _isBannerMode ? const Size(256, 90) : const Size(96, 96),
                              painter: _LiveGifPreviewPainter(
                                t: _animCtrl.value,
                                text: _textCtrl.text,
                                primary: VoxColors.fromHex(_primaryHex),
                                secondary: VoxColors.fromHex(_secondaryHex),
                                preset: _preset,
                                isBanner: _isBannerMode,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'PRÉVIA GIF89a AO VIVO',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontFamily: 'JetBrainsMono',
                            color: VoxColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Controls
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _textCtrl,
                                maxLength: _isBannerMode ? 22 : 6,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  labelText:
                                      _isBannerMode ? 'Texto/frase do GIF (opcional)' : 'Texto ou Emoji',
                                  hintText: _isBannerMode ? 'LERUYA • LIVE' : 'GG ou 🔥',
                                  counterText: '',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _nameCtrl,
                                maxLength: 24,
                                decoration: const InputDecoration(
                                  labelText: 'Atalho (:nome:)',
                                  hintText: 'gg_neon',
                                  counterText: '',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: GifAnimPreset.values.map((p) {
                            final sel = _preset == p;
                            return ChoiceChip(
                              selected: sel,
                              avatar: Icon(p.icon, size: 15),
                              label: Text(p.label, style: const TextStyle(fontSize: 11.5)),
                              onSelected: (_) => setState(() => _preset = p),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const Text('Cores: ',
                                style: TextStyle(fontSize: 11, color: VoxColors.textMuted)),
                            ...VoxColors.rolePalette.take(7).map((hex) {
                              final sel = _primaryHex == hex;
                              return Padding(
                                padding: const EdgeInsets.only(right: 5),
                                child: InkWell(
                                  onTap: () => setState(() => _primaryHex = hex),
                                  child: Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      color: VoxColors.fromHex(hex),
                                      shape: BoxShape.circle,
                                      border: sel
                                          ? Border.all(color: Colors.white, width: 2)
                                          : null,
                                    ),
                                  ),
                                ),
                              );
                            }),
                            const SizedBox(width: 6),
                            const Text('→ ',
                                style: TextStyle(fontSize: 11, color: VoxColors.textMuted)),
                            ...VoxColors.rolePalette.reversed.take(5).map((hex) {
                              final sel = _secondaryHex == hex;
                              return Padding(
                                padding: const EdgeInsets.only(right: 5),
                                child: InkWell(
                                  onTap: () => setState(() => _secondaryHex = hex),
                                  child: Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      color: VoxColors.fromHex(hex),
                                      shape: BoxShape.circle,
                                      border: sel
                                          ? Border.all(color: Colors.white, width: 2)
                                          : null,
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (srv != null) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _shareWithCurrentServer,
                  title: Text(
                    'Disponibilizar também para todos os membros de "${srv.name}"',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  onChanged: (v) => setState(() => _shareWithCurrentServer = v ?? false),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: _generating ? null : () => _generateAndSave(),
                    icon: _generating
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 17),
                    label: Text(
                      _isBannerMode
                          ? 'Gerar GIF Animado & Salvar na Galeria'
                          : 'Gerar Emoji Animado (.GIF) para Reações',
                    ),
                  ),
                  if (_isBannerMode)
                    OutlinedButton.icon(
                      onPressed: _generating
                          ? null
                          : () => _generateAndSave(applyAsProfileBanner: true),
                      icon: const Icon(Icons.panorama_horizontal_select_rounded, size: 16),
                      label: const Text('Gerar & Definir como Banner do Meu Perfil'),
                    ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        // 2. Import Existing Animated GIF / PNG / WebP from Disk
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: VoxColors.graphiteBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'IMPORTAR GIF ANIMADO OU IMAGEM DO SEU PC / CELULAR',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'JetBrainsMono',
                  color: VoxColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Envie qualquer arquivo .GIF animado, .PNG, .WebP ou .JPG mantendo 100% dos quadros originais.',
                style: TextStyle(fontSize: 12, color: VoxColors.textMuted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickFileToImport,
                    icon: const Icon(Icons.folder_open_rounded, size: 17),
                    label: Text(
                      _importedFilename != null
                          ? 'Selecionado: $_importedFilename'
                          : 'Escolher Arquivo (.GIF / .PNG / .WebP)',
                    ),
                  ),
                  if (_importedBytes != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        _importedBytes!,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                      ),
                    ),
                    SizedBox(
                      width: 160,
                      child: TextField(
                        controller: _importNameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nome (:atalho:)',
                          isDense: true,
                        ),
                      ),
                    ),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'EMOJI', label: Text('Reação')),
                        ButtonSegment(value: 'GIF', label: Text('GIF')),
                      ],
                      selected: {_importKind},
                      onSelectionChanged: (s) => setState(() => _importKind = s.first),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: VoxColors.emerald),
                      onPressed: _uploadingImport ? null : _uploadImportedAsset,
                      icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                      label: Text(_uploadingImport ? 'Salvando...' : 'Salvar'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),

        if (_statusMsg != null) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: (_statusIsError ? VoxColors.crimson : VoxColors.emerald)
                  .withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _statusIsError ? VoxColors.crimson : VoxColors.emerald,
              ),
            ),
            child: Text(_statusMsg!, style: const TextStyle(fontSize: 12.5)),
          ),
        ],

        const SizedBox(height: 20),

        // 3. Library of Created Custom Emojis & GIFs
        Text(
          'BIBLIOTECA DE EMOJIS & GIFS DISPONÍVEIS (${assets.length})',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            fontFamily: 'JetBrainsMono',
            color: VoxColors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        if (assets.isEmpty)
          const Text(
            'Nenhum emoji ou GIF personalizado salvo ainda. Gere seu primeiro GIF animado acima!',
            style: TextStyle(fontSize: 12.5, color: VoxColors.textMuted),
          )
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: assets.map((a) {
              final canDelete = a.creatorId == widget.controller.currentUser?.id;
              return Container(
                width: 175,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: VoxColors.graphiteSidebar,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: VoxColors.graphiteBorder),
                ),
                child: Column(
                  children: [
                    SizedBox(
                      height: 54,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          VoxConfig.resolveMediaUrl(a.imageUrl),
                          fit: a.kind == 'GIF' ? BoxFit.cover : BoxFit.contain,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.broken_image_outlined, size: 24),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (a.isAnimated)
                          Container(
                            margin: const EdgeInsets.only(right: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: VoxColors.blurpleTint,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'GIF',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                color: VoxColors.blurple,
                              ),
                            ),
                          ),
                        Flexible(
                          child: Text(
                            ':${a.name}:',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontFamily: 'JetBrainsMono',
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Tooltip(
                          message: 'Usar como Banner do meu Perfil',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () async {
                              if (widget.onApplyAsProfileBanner != null) {
                                widget.onApplyAsProfileBanner!(a.rawFilename);
                                return;
                              }
                              await widget.controller.updateProfile(bannerUrl: a.rawFilename);
                              if (mounted) {
                                setState(() {
                                  _statusIsError = false;
                                  _statusMsg =
                                      '":${a.name}:" aplicado como Banner do seu perfil!';
                                });
                              }
                            },
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              child: Text(
                                'Usar no Banner',
                                style: TextStyle(fontSize: 10.5, color: VoxColors.emerald),
                              ),
                            ),
                          ),
                        ),
                        if (canDelete)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Excluir',
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 15, color: VoxColors.crimson),
                            onPressed: () => widget.controller.deleteCustomAsset(a.id),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
      ],
    );
  }
}

class _LiveGifPreviewPainter extends CustomPainter {
  const _LiveGifPreviewPainter({
    required this.t,
    required this.text,
    required this.primary,
    required this.secondary,
    required this.preset,
    required this.isBanner,
  });

  final double t;
  final String text;
  final Color primary;
  final Color secondary;
  final GifAnimPreset preset;
  final bool isBanner;

  @override
  void paint(Canvas canvas, Size size) {
    GifStudioGenerator.paintStudioFrame(
      canvas: canvas,
      size: size,
      t: t,
      text: text,
      primary: primary,
      secondary: secondary,
      preset: preset,
      isBanner: isBanner,
    );
  }

  @override
  bool shouldRepaint(covariant _LiveGifPreviewPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.text != text ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.preset != preset ||
      oldDelegate.isBanner != isBanner;
}
