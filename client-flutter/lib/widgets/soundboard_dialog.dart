import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../core/security.dart';
import '../core/theme.dart';
import '../services/soundboard_service.dart';
import '../state/app_controller.dart';

/// Opens the Discord-style Voice Call Soundboard ("Painel de Efeitos Sonoros estilo Ratinho").
Future<void> showSoundboardDialog(
  BuildContext context,
  AppController controller,
) async {
  await SoundboardService.instance.ensureLoaded();
  if (!context.mounted) return;

  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Painel de Efeitos Sonoros',
    barrierColor: Colors.black.withValues(alpha: 0.62),
    transitionDuration: const Duration(milliseconds: 190),
    pageBuilder: (ctx, _, __) => _SoundboardDialog(controller: controller),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _SoundboardDialog extends StatefulWidget {
  const _SoundboardDialog({required this.controller});
  final AppController controller;

  @override
  State<_SoundboardDialog> createState() => _SoundboardDialogState();
}

class _SoundboardDialogState extends State<_SoundboardDialog> {
  final SoundboardService _sb = SoundboardService.instance;
  bool _addingNew = false;
  bool _busyPicking = false;
  String? _errorMsg;
  String? _lastPlayedId;

  final TextEditingController _nameCtrl = TextEditingController();
  String _chosenEmoji = '🐭';
  Uint8List? _pickedBytes;
  String? _pickedFilename;
  String _pickedExt = 'mp3';

  static const List<String> _emojiChoices = [
    '🐭',
    '🐴',
    '🔊',
    '😂',
    '💀',
    '📯',
    '🔥',
    '🎉',
    '🥁',
    '🚨',
    '🎺',
    '⚡',
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _triggerClip(SoundboardClip clip) async {
    setState(() {
      _lastPlayedId = clip.id;
      _errorMsg = null;
    });
    await widget.controller.triggerSoundboardClip(clip);
  }

  Future<void> _pickFile() async {
    if (_busyPicking) return;
    setState(() {
      _busyPicking = true;
      _errorMsg = null;
    });
    try {
      final picked = await _sb.pickCustomAudioFile();
      if (!mounted || picked == null) return;
      if (picked.bytes.length > SoundboardService.maxCustomClipBytes) {
        final kb = (picked.bytes.length / 1024).round();
        setState(() {
          _errorMsg =
              'Esse arquivo tem $kb KB. Escolha um corte de áudio curto de até 460 KB (~5 a 10 segundos em MP3).';
        });
        return;
      }
      final baseName = picked.filename.replaceAll(RegExp(r'\.[^.]+$'), '');
      setState(() {
        _pickedBytes = picked.bytes;
        _pickedFilename = picked.filename;
        _pickedExt = picked.ext;
        if (_nameCtrl.text.trim().isEmpty) {
          _nameCtrl.text = baseName.length > 22 ? baseName.substring(0, 22) : baseName;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMsg = SecuritySanitizer.redact(e));
    } finally {
      if (mounted) setState(() => _busyPicking = false);
    }
  }

  Future<void> _saveCustomClip() async {
    if (_pickedBytes == null) {
      setState(() => _errorMsg = 'Escolha primeiro um arquivo .mp3 ou .wav do seu dispositivo.');
      return;
    }
    try {
      final created = await _sb.addCustomClip(
        label: _nameCtrl.text,
        emoji: _chosenEmoji,
        bytes: _pickedBytes!,
        ext: _pickedExt,
      );
      if (!mounted) return;
      setState(() {
        _addingNew = false;
        _pickedBytes = null;
        _pickedFilename = null;
        _nameCtrl.clear();
        _errorMsg = null;
      });
      await _triggerClip(created);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMsg = SecuritySanitizer.redact(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final presets = SoundboardService.builtInPresets;
    final customs = _sb.customClips;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 540,
          constraints: const BoxConstraints(maxHeight: 590),
          margin: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: VoxColors.graphiteBorder, width: 1.3),
            boxShadow: const [
              BoxShadow(color: Colors.black54, blurRadius: 36, offset: Offset(0, 16)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
                decoration: BoxDecoration(
                  color: VoxColors.graphiteDeepest,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                  border: Border(bottom: BorderSide(color: VoxColors.graphiteBorder)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: VoxColors.blurpleTint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.campaign_rounded, color: VoxColors.blurple, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Painel de Efeitos Sonoros (Soundboard)',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                          ),
                          Text(
                            'Clique para tocar ao vivo para todo mundo na chamada!',
                            style: TextStyle(fontSize: 12, color: VoxColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: _addingNew ? VoxColors.slate : VoxColors.emerald,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      onPressed: () => setState(() {
                        _addingNew = !_addingNew;
                        _errorMsg = null;
                      }),
                      icon: Icon(_addingNew ? Icons.close_rounded : Icons.upload_file_rounded,
                          size: 16),
                      label: Text(
                        _addingNew ? 'Cancelar' : '+ Meu Áudio',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Fechar',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
              ),

              if (_errorMsg != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  color: VoxColors.crimsonSoft,
                  child: Text(
                    _errorMsg!,
                    style: TextStyle(
                      color: VoxColors.crimson,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),

              // Body
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_addingNew) ...[
                        _buildAddCustomForm(),
                        const SizedBox(height: 18),
                      ],

                      if (customs.isNotEmpty) ...[
                        Text(
                          'MEUS EFEITOS PERSONALIZADOS — ${customs.length}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'JetBrainsMono',
                            letterSpacing: 0.5,
                            color: VoxColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: customs
                              .map(
                                (clip) => _SoundPadTile(
                                  clip: clip,
                                  highlighted: _lastPlayedId == clip.id,
                                  onTap: () => _triggerClip(clip),
                                  onDelete: () async {
                                    await _sb.removeCustomClip(clip.id);
                                    if (mounted) setState(() {});
                                  },
                                ),
                              )
                              .toList(),
                        ),
                        const SizedBox(height: 20),
                      ],

                      const Text(
                        'CLÁSSICOS DA CALL (PRONTOS PARA USAR)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'JetBrainsMono',
                          letterSpacing: 0.5,
                          color: VoxColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: presets
                            .map(
                              (clip) => _SoundPadTile(
                                clip: clip,
                                highlighted: _lastPlayedId == clip.id,
                                onTap: () => _triggerClip(clip),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAddCustomForm() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: VoxColors.graphiteDeepest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: VoxColors.blurple.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Adicionar Áudio da Sua Escolha (.mp3, .wav, .m4a)',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          const SizedBox(height: 4),
          const Text(
            'Escolha qualquer áudio curto do seu computador (ex.: bordões do Ratinho, memes, buzinas até 460 KB).',
            style: TextStyle(fontSize: 11.5, color: VoxColors.textMuted),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _busyPicking ? null : _pickFile,
                icon: const Icon(Icons.audio_file_outlined, size: 17),
                label: Text(_pickedFilename ?? 'Escolher arquivo de áudio...'),
              ),
              if (_pickedBytes != null) ...[
                const SizedBox(width: 8),
                Text(
                  '${(_pickedBytes!.length / 1024).toStringAsFixed(0)} KB',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontFamily: 'JetBrainsMono',
                    color: VoxColors.emerald,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _emojiChoices.map((em) {
              final sel = _chosenEmoji == em;
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _chosenEmoji = em),
                child: Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: sel ? VoxColors.blurpleTint : VoxColors.graphiteSidebar,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: sel ? VoxColors.blurple : VoxColors.graphiteBorder,
                    ),
                  ),
                  child: Text(em, style: const TextStyle(fontSize: 17)),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nameCtrl,
                  maxLength: 24,
                  decoration: const InputDecoration(
                    hintText: 'Nome do botão (ex.: Rapaz!, Ui!, Pare!)',
                    counterText: '',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: VoxColors.emerald),
                onPressed: _saveCustomClip,
                icon: const Icon(Icons.check_rounded, size: 17),
                label: const Text('Salvar e Tocar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SoundPadTile extends StatelessWidget {
  const _SoundPadTile({
    required this.clip,
    required this.highlighted,
    required this.onTap,
    this.onDelete,
  });

  final SoundboardClip clip;
  final bool highlighted;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 156,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            decoration: BoxDecoration(
              color: highlighted ? VoxColors.blurpleTint : VoxColors.graphiteDeepest,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: highlighted ? VoxColors.emerald : VoxColors.graphiteBorder,
                width: highlighted ? 1.8 : 1.0,
              ),
            ),
            child: Row(
              children: [
                Text(clip.emoji, style: const TextStyle(fontSize: 21)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    clip.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (onDelete != null)
                  InkWell(
                    onTap: onDelete,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(Icons.delete_outline_rounded,
                          size: 15, color: VoxColors.crimson),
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
