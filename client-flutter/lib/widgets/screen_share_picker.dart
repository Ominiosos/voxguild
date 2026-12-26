import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../core/theme.dart';
import '../state/app_controller.dart';

/// Opens Discord-style Screen / Application Window picker on Desktop,
/// or triggers OS native screen capture directly on Android / iOS.
Future<void> promptAndStartScreenShare(
  BuildContext context,
  AppController controller,
) async {
  if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS) {
    await controller.startVoiceScreenShare();
    return;
  }

  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Compartilhar Tela',
    barrierColor: Colors.black.withValues(alpha: 0.75),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (ctx, _, __) => _ScreenSharePickerDialog(controller: controller),
    transitionBuilder: (ctx, anim, _, child) {
      final bounce = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.85, end: 1.0).animate(bounce),
          child: child,
        ),
      );
    },
  );
}

class _ScreenSharePickerDialog extends StatefulWidget {
  const _ScreenSharePickerDialog({required this.controller});
  final AppController controller;

  @override
  State<_ScreenSharePickerDialog> createState() => _ScreenSharePickerDialogState();
}

class _ScreenSharePickerDialogState extends State<_ScreenSharePickerDialog> {
  SourceType _tab = SourceType.Screen;
  List<DesktopCapturerSource> _sources = [];
  DesktopCapturerSource? _selected;
  bool _loading = true;
  int _maxHeight = 1080;
  int _fps = 30;
  String? _error;

  @override
  void initState() {
    super.initState();
    _maxHeight = widget.controller.userPrefs.defaultScreenHeight;
    _fps = widget.controller.userPrefs.defaultScreenFps;
    _loadSources();
  }

  Future<void> _loadSources() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await desktopCapturer.getSources(
        types: [_tab],
        thumbnailSize: ThumbnailSize(320, 180),
      );
      if (!mounted) return;
      setState(() {
        _sources = list;
        _selected = list.isNotEmpty ? list.first : null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 660,
          height: 540,
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: VoxColors.graphiteBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 36,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(22, 18, 14, 14),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: VoxColors.graphiteBorder)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: VoxColors.blurpleTint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.screen_share_rounded,
                          color: VoxColors.blurple, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Compartilhar sua Tela',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'SpaceGrotesk',
                            ),
                          ),
                          Text(
                            'Escolha uma tela inteira ou janela de aplicativo para transmitir ao vivo.',
                            style: TextStyle(fontSize: 12, color: VoxColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Atualizar miniaturas',
                      onPressed: _loadSources,
                      icon: const Icon(Icons.refresh_rounded, color: VoxColors.textSecondary),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: VoxColors.textSecondary),
                    ),
                  ],
                ),
              ),

              // Tabs + Quality selector
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Row(
                  children: [
                    SegmentedButton<SourceType>(
                      segments: const [
                        ButtonSegment(
                          value: SourceType.Screen,
                          icon: Icon(Icons.monitor_rounded, size: 16),
                          label: Text('Telas Inteiras'),
                        ),
                        ButtonSegment(
                          value: SourceType.Window,
                          icon: Icon(Icons.web_asset_rounded, size: 16),
                          label: Text('Janelas'),
                        ),
                      ],
                      selected: {_tab},
                      onSelectionChanged: (s) {
                        _tab = s.first;
                        _loadSources();
                      },
                    ),
                    const Spacer(),
                    ChoiceChip(
                      label: const Text('720p 30fps', style: TextStyle(fontSize: 11)),
                      selected: _maxHeight == 720 && _fps == 30,
                      onSelected: (_) => setState(() {
                        _maxHeight = 720;
                        _fps = 30;
                      }),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text('1080p 30fps', style: TextStyle(fontSize: 11)),
                      selected: _maxHeight == 1080 && _fps == 30,
                      onSelected: (_) => setState(() {
                        _maxHeight = 1080;
                        _fps = 30;
                      }),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text('1080p 60fps', style: TextStyle(fontSize: 11)),
                      selected: _maxHeight == 1080 && _fps == 60,
                      onSelected: (_) => setState(() {
                        _maxHeight = 1080;
                        _fps = 60;
                      }),
                    ),
                  ],
                ),
              ),

              // Source Thumbnails Grid
              Expanded(
                child: _loading
                    ? Center(child: CircularProgressIndicator(color: VoxColors.blurple))
                    : _error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text(
                                'Não foi possível listar janelas ($_error). Clique em "Transmitir Padrão" abaixo.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: VoxColors.textMuted),
                              ),
                            ),
                          )
                        : _sources.isEmpty
                            ? const Center(
                                child: Text('Nenhuma fonte encontrada nesta aba.',
                                    style: TextStyle(color: VoxColors.textMuted)),
                              )
                            : GridView.builder(
                                padding: const EdgeInsets.all(18),
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 12,
                                  childAspectRatio: 1.32,
                                ),
                                itemCount: _sources.length,
                                itemBuilder: (_, idx) {
                                  final src = _sources[idx];
                                  final isSel = _selected?.id == src.id;
                                  final thumb = src.thumbnail;
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => setState(() => _selected = src),
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 120),
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: VoxColors.graphiteDeepest,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: isSel ? VoxColors.blurple : VoxColors.graphiteBorder,
                                          width: isSel ? 2.5 : 1,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          Expanded(
                                            child: ClipRRect(
                                              borderRadius: BorderRadius.circular(8),
                                              child: (thumb != null && thumb.isNotEmpty)
                                                  ? Image.memory(thumb, fit: BoxFit.cover)
                                                  : Container(
                                                      color: VoxColors.graphiteElevated,
                                                      child: Icon(
                                                        _tab == SourceType.Screen
                                                            ? Icons.monitor_rounded
                                                            : Icons.web_asset_rounded,
                                                        size: 32,
                                                        color: VoxColors.textMuted,
                                                      ),
                                                    ),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            src.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight:
                                                  isSel ? FontWeight.w700 : FontWeight.w500,
                                              color: isSel
                                                  ? VoxColors.textPrimary
                                                  : VoxColors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
              ),

              // Footer
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  color: VoxColors.graphiteDeepest,
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancelar'),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: VoxColors.blurple),
                      onPressed: () async {
                        final picked = _selected;
                        Navigator.pop(context);
                        await widget.controller.startVoiceScreenShare(
                          desktopSource: picked,
                          fps: _fps,
                          maxHeight: _maxHeight,
                        );
                      },
                      icon: const Icon(Icons.live_tv_rounded, size: 18),
                      label: const Text('Transmitir Ao Vivo'),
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
