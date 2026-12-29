import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/voice_service.dart';
import '../state/app_controller.dart';
import 'audio_settings_dialog.dart';
import 'badrolls_features.dart';
import 'chat_view.dart';
import 'common_widgets.dart';
import 'friends_view.dart';
import 'ominiosos_branding.dart';
import 'screen_share_picker.dart';
import 'soundboard_dialog.dart';
import 'user_settings_dialog.dart';

class _ActiveVideoFeed {
  const _ActiveVideoFeed({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.isScreen,
    required this.isLocal,
    required this.renderer,
  });

  final String id; // "<source>:<userId>"
  final String userId;
  final String displayName;
  final bool isScreen;
  final bool isLocal;
  final RTCVideoRenderer renderer;
}

class VoiceStageView extends StatefulWidget {
  const VoiceStageView({super.key, required this.controller, required this.channel});
  final AppController controller;
  final Channel channel;

  @override
  State<VoiceStageView> createState() => _VoiceStageViewState();
}

class _VoiceStageViewState extends State<VoiceStageView> {
  final FocusNode _kbFocus = FocusNode();
  String? _selectedSpotlightId;
  bool _cinemaExpanded = false;

  @override
  void dispose() {
    _kbFocus.dispose();
    super.dispose();
  }

  List<_ActiveVideoFeed> _collectVideoFeeds(AppController c) {
    final vs = c.voiceService;
    final me = c.currentUser;
    final nameById = <String, String>{
      for (final p in c.voiceParticipants) p.userId: p.displayName,
      if (me != null) me.id: me.displayName,
    };

    final feeds = <_ActiveVideoFeed>[];

    if (vs.screenSharing && vs.localScreenRenderer != null && me != null) {
      feeds.add(_ActiveVideoFeed(
        id: 'screen:${me.id}',
        userId: me.id,
        displayName: '${me.displayName} (Você)',
        isScreen: true,
        isLocal: true,
        renderer: vs.localScreenRenderer!,
      ));
    }
    vs.remoteScreenRenderers.forEach((uid, renderer) {
      feeds.add(_ActiveVideoFeed(
        id: 'screen:$uid',
        userId: uid,
        displayName: nameById[uid] ?? 'Participante',
        isScreen: true,
        isLocal: false,
        renderer: renderer,
      ));
    });

    if (vs.cameraOn && vs.localCameraRenderer != null && me != null) {
      feeds.add(_ActiveVideoFeed(
        id: 'cam:${me.id}',
        userId: me.id,
        displayName: '${me.displayName} (Você)',
        isScreen: false,
        isLocal: true,
        renderer: vs.localCameraRenderer!,
      ));
    }
    vs.remoteCameraRenderers.forEach((uid, renderer) {
      feeds.add(_ActiveVideoFeed(
        id: 'cam:$uid',
        userId: uid,
        displayName: nameById[uid] ?? 'Participante',
        isScreen: false,
        isLocal: false,
        renderer: renderer,
      ));
    });

    return feeds;
  }

  RTCVideoRenderer? _cameraRendererFor(AppController c, String userId) {
    final vs = c.voiceService;
    if (userId == c.currentUser?.id && vs.cameraOn) {
      return vs.localCameraRenderer;
    }
    return vs.remoteCameraRenderers[userId];
  }

  void _copyInviteToClipboard(BuildContext context, AppController c) {
    final code = c.selectedServer?.inviteCode ?? '';
    if (code.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: code));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Código do Santuário copiado ($code)! Envie aos seus amigos para entrarem na call.',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chame seus amigos pela aba Amigos & Pactos!'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final diag = c.voiceDiagnostics;
    final participants = c.voiceParticipants;

    final videoFeeds = _collectVideoFeeds(c);
    _ActiveVideoFeed? spotlight;
    if (videoFeeds.isNotEmpty) {
      spotlight = videoFeeds.cast<_ActiveVideoFeed?>().firstWhere(
            (f) => f!.id == _selectedSpotlightId,
            orElse: () => null,
          );
      spotlight ??= videoFeeds.firstWhere(
        (f) => f.isScreen,
        orElse: () => videoFeeds.first,
      );
    }

    return KeyboardListener(
      focusNode: _kbFocus,
      autofocus: true,
      onKeyEvent: (event) {
        if (!c.voicePttMode) return;
        if (FocusManager.instance.primaryFocus?.context?.widget is EditableText) {
          return;
        }
        if (event.logicalKey == LogicalKeyboardKey.space) {
          if (event is KeyDownEvent) {
            c.setVoicePttPressed(true);
          } else if (event is KeyUpEvent) {
            c.setVoicePttPressed(false);
          }
        }
      },
      child: Container(
        color: VoxColors.ominiososBlack,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compactMobile = constraints.maxWidth < 760;
            final sideChatWidth = constraints.maxWidth >= 1260 ? 404.0 : 368.0;

            // Full-height, flush edge-to-edge docked right chat column (exact Discord call chat layout!)
            final sideChatPanel = Container(
              width: compactMobile ? constraints.maxWidth : sideChatWidth,
              decoration: BoxDecoration(
                color: VoxColors.graphiteChat,
                border: compactMobile
                    ? null
                    : Border(left: BorderSide(color: VoxColors.graphiteBorder)),
              ),
              child: ChatView(
                controller: c,
                title: widget.channel.name,
                subtitle: 'Bate-papo da chamada',
                forVoiceSideChat: true,
                onCloseSideChat: c.toggleVoiceSideChat,
              ),
            );

            final callColumn = Column(
              children: [
                // 48px Minimal Dark Theater Top Bar (aligned pixel-for-pixel with docked chat header)
                Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: VoxColors.ominiososBlack,
                    border: Border(
                      bottom: BorderSide(
                        color: diag.state == VoiceConnectionState.error
                            ? VoxColors.crimson.withValues(alpha: 0.7)
                            : VoxColors.graphiteBorder.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        diag.state == VoiceConnectionState.error
                            ? Icons.error_outline_rounded
                            : Icons.volume_up_rounded,
                        color: diag.state == VoiceConnectionState.error
                            ? VoxColors.crimson
                            : VoxColors.textSecondary,
                        size: 19,
                      ),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          widget.channel.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: VoxColors.textPrimary,
                          ),
                        ),
                      ),
                      if (diag.state == VoiceConnectionState.connecting) ...[
                        const SizedBox(width: 10),
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: VoxColors.amber,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'Conectando...',
                          style: TextStyle(
                            fontSize: 11,
                            color: VoxColors.amber,
                            fontFamily: 'JetBrainsMono',
                          ),
                        ),
                      ] else if (diag.pingMs != null &&
                          diag.state == VoiceConnectionState.connected) ...[
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: VoxColors.emeraldSoft,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '${diag.pingMs} ms',
                            style: const TextStyle(
                              color: VoxColors.emerald,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'JetBrainsMono',
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      // Top-right Discord-style speech bubble toggle with unread badge
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Tooltip(
                            message: c.voiceSideChatOpen
                                ? 'Ocultar bate-papo'
                                : 'Mostrar bate-papo',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: c.toggleVoiceSideChat,
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: c.voiceSideChatOpen
                                      ? VoxColors.graphiteElevated
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                  border: c.voiceSideChatOpen
                                      ? Border.all(
                                          color: VoxColors.ominiososGold
                                              .withValues(alpha: 0.45),
                                        )
                                      : null,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      c.voiceSideChatOpen
                                          ? Icons.chat_bubble_rounded
                                          : Icons.chat_bubble_outline_rounded,
                                      size: 17,
                                      color: c.voiceSideChatOpen
                                          ? VoxColors.ominiososGold
                                          : VoxColors.textSecondary,
                                    ),
                                    if (!c.voiceSideChatOpen) ...[
                                      const SizedBox(width: 6),
                                      const Text(
                                        'Chat',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: VoxColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (c.voiceSideChatUnread > 0 && !c.voiceSideChatOpen)
                            Positioned(
                              right: -4,
                              top: -4,
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: VoxColors.crimson,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  '${c.voiceSideChatUnread}',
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
                    ],
                  ),
                ),

                // Live Soundboard Banner
                if (c.activeSoundboardEvent != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                    decoration: BoxDecoration(
                      color: VoxColors.amber.withValues(alpha: 0.14),
                      border: Border(
                        bottom: BorderSide(color: VoxColors.amber.withValues(alpha: 0.4)),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          c.activeSoundboardEvent!.emoji,
                          style: const TextStyle(fontSize: 17),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '🔊 ${c.activeSoundboardEvent!.displayName} tocou: ${c.activeSoundboardEvent!.label}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                if (c.voiceLoopback)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    color: VoxColors.blurpleTint,
                    child: Row(
                      children: [
                        Icon(Icons.hearing_rounded, color: VoxColors.blurple, size: 17),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Retorno de voz SFU ativo: você está ouvindo seu próprio microfone.',
                            style: TextStyle(color: VoxColors.textPrimary, fontSize: 12),
                          ),
                        ),
                        TextButton(
                          onPressed: c.toggleVoiceLoopback,
                          child: const Text('Desativar'),
                        ),
                      ],
                    ),
                  ),

                if (diag.state == VoiceConnectionState.error ||
                    diag.state == VoiceConnectionState.warning)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: diag.state == VoiceConnectionState.error
                          ? const Color(0xFF2D1118)
                          : const Color(0xFF2B220E),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: diag.state == VoiceConnectionState.error
                            ? VoxColors.crimson
                            : VoxColors.amber,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          diag.state == VoiceConnectionState.error
                              ? Icons.error_outline_rounded
                              : Icons.mic_off_rounded,
                          color: diag.state == VoiceConnectionState.error
                              ? VoxColors.crimson
                              : VoxColors.amber,
                          size: 21,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                diag.headline,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 12.5),
                              ),
                              if (diag.details != null && diag.details!.isNotEmpty)
                                Text(
                                  diag.details!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: VoxColors.textSecondary,
                                    fontSize: 11,
                                    fontFamily: 'JetBrainsMono',
                                  ),
                                ),
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: diag.state == VoiceConnectionState.error
                                ? VoxColors.crimson
                                : VoxColors.blurple,
                          ),
                          onPressed: c.retryVoice,
                          icon: const Icon(Icons.refresh_rounded, size: 14),
                          label: const Text('Reconectar'),
                        ),
                      ],
                    ),
                  ),

                // Main Theater Stage
                Expanded(
                  child: spotlight != null
                      ? _buildCinemaStage(context, c, spotlight, videoFeeds, participants)
                      : _buildTheaterGrid(context, c, diag, participants),
                ),

                // PTT Hold Pill (only when Push-to-Talk mode is active)
                if (c.voicePttMode && diag.state != VoiceConnectionState.error)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GestureDetector(
                      onTapDown: (_) => c.setVoicePttPressed(true),
                      onTapUp: (_) => c.setVoicePttPressed(false),
                      onTapCancel: () => c.setVoicePttPressed(false),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 100),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        decoration: BoxDecoration(
                          color: c.voicePttPressed
                              ? VoxColors.emerald
                              : VoxColors.graphiteElevated,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: c.voicePttPressed
                                ? VoxColors.emerald
                                : VoxColors.ominiososGold.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              c.voicePttPressed ? Icons.mic_rounded : Icons.touch_app_rounded,
                              size: 16,
                              color: c.voicePttPressed
                                  ? VoxColors.ominiososBlack
                                  : VoxColors.ominiososCream,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              c.voicePttPressed
                                  ? 'TRANSMITINDO VOZ...'
                                  : 'SEGURE ESPAÇO OU CLIQUE PARA FALAR',
                              style: TextStyle(
                                color: c.voicePttPressed
                                    ? VoxColors.ominiososBlack
                                    : VoxColors.ominiososCream,
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Sleek Bottom Floating Discord-style Control Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Row(
                    children: [
                      // Left quick invite button (like bottom-left of Discord screenshot!)
                      Tooltip(
                        message: 'Convidar amigos para voz',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _copyInviteToClipboard(context, c),
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(
                              Icons.person_add_alt_1_rounded,
                              size: 20,
                              color: VoxColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      // Center Pill Control Dock
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(
                          color: VoxColors.graphiteSidebar,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: VoxColors.graphiteBorder),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black54,
                              blurRadius: 18,
                              offset: Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            // Mic + Audio Settings Split Pill
                            Container(
                              decoration: BoxDecoration(
                                color: (!c.voiceMicAvailable || c.voiceMuted)
                                    ? VoxColors.crimsonSoft
                                    : (c.voiceLiveMicLevel >= 6
                                        ? VoxColors.emeraldSoft
                                        : VoxColors.graphiteElevated),
                                borderRadius: BorderRadius.circular(10),
                                border: c.voiceLiveMicLevel >= 6 &&
                                        !c.voiceMuted &&
                                        c.voiceMicAvailable
                                    ? Border.all(
                                        color: VoxColors.emerald.withValues(alpha: 0.6),
                                      )
                                    : null,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Tooltip(
                                    message: c.voiceMuted ? 'Desmutar' : 'Mutar microfone',
                                    child: InkWell(
                                      borderRadius: const BorderRadius.horizontal(
                                          left: Radius.circular(10)),
                                      onTap: c.toggleVoiceMute,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 11, vertical: 9),
                                        child: Icon(
                                          (!c.voiceMicAvailable || c.voiceMuted)
                                              ? Icons.mic_off_rounded
                                              : Icons.mic_rounded,
                                          size: 20,
                                          color: (!c.voiceMicAvailable || c.voiceMuted)
                                              ? VoxColors.crimson
                                              : (c.voiceLiveMicLevel >= 6
                                                  ? VoxColors.emerald
                                                  : VoxColors.textPrimary),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Container(
                                    width: 1,
                                    height: 20,
                                    color: VoxColors.graphiteBorder.withValues(alpha: 0.7),
                                  ),
                                  Tooltip(
                                    message: 'Configurar Microfone, Fone e Câmera',
                                    child: InkWell(
                                      borderRadius: const BorderRadius.horizontal(
                                          right: Radius.circular(10)),
                                      onTap: () => showAudioSettingsDialog(context, c),
                                      child: const Padding(
                                        padding:
                                            EdgeInsets.symmetric(horizontal: 6, vertical: 9),
                                        child: Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          size: 17,
                                          color: VoxColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            _DockIconBtn(
                              tooltip: c.voiceDeafened ? 'Ativar áudio' : 'Ensurdecer',
                              icon: c.voiceDeafened
                                  ? Icons.headset_off_rounded
                                  : Icons.headset_rounded,
                              activeDanger: c.voiceDeafened,
                              onTap: c.toggleVoiceDeafen,
                            ),
                            _DockIconBtn(
                              tooltip:
                                  c.voiceCameraOn ? 'Desligar câmera' : 'Ligar câmera',
                              icon: c.voiceCameraOn
                                  ? Icons.videocam_rounded
                                  : Icons.videocam_off_rounded,
                              activeSuccess: c.voiceCameraOn,
                              onTap: c.toggleVoiceCamera,
                            ),
                            _DockIconBtn(
                              tooltip: c.voiceScreenSharing
                                  ? 'Parar compartilhamento de tela'
                                  : 'Compartilhar tela',
                              icon: c.voiceScreenSharing
                                  ? Icons.stop_screen_share_rounded
                                  : Icons.screen_share_rounded,
                              activeSuccess: c.voiceScreenSharing,
                              onTap: () {
                                if (c.voiceScreenSharing) {
                                  c.stopVoiceScreenShare();
                                } else {
                                  promptAndStartScreenShare(context, c);
                                }
                              },
                            ),
                            _DockIconBtn(
                              tooltip: 'Efeitos Sonoros (Soundboard)',
                              icon: Icons.campaign_rounded,
                              activeAccent: c.activeSoundboardEvent != null,
                              onTap: () => showSoundboardDialog(context, c),
                            ),
                            _DockIconBtn(
                              tooltip: 'Rolar Dados RPG & Vampiro V5 na Call',
                              icon: Icons.casino_rounded,
                              activeGold: true,
                              onTap: () {
                                if (!c.voiceSideChatOpen) {
                                  c.toggleVoiceSideChat();
                                }
                                showBadRollsDiceTrayDialog(
                                  context,
                                  c,
                                  forVoiceSideChat: true,
                                );
                              },
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Mais opções da chamada',
                              color: VoxColors.graphiteSidebar,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(color: VoxColors.graphiteBorder),
                              ),
                              onSelected: (val) {
                                if (val == 'ptt') {
                                  c.toggleVoicePttMode();
                                } else if (val == 'loopback') {
                                  c.toggleVoiceLoopback();
                                } else if (val == 'settings') {
                                  showAudioSettingsDialog(context, c);
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem<String>(
                                  value: 'ptt',
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.radio_button_checked_rounded,
                                        size: 17,
                                        color: c.voicePttMode
                                            ? VoxColors.ominiososGold
                                            : VoxColors.textSecondary,
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        c.voicePttMode
                                            ? 'Desativar Push-to-Talk (PTT)'
                                            : 'Ativar Push-to-Talk (PTT)',
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuItem<String>(
                                  value: 'loopback',
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.hearing_rounded,
                                        size: 17,
                                        color: c.voiceLoopback
                                            ? VoxColors.emerald
                                            : VoxColors.textSecondary,
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        c.voiceLoopback
                                            ? 'Desativar Teste de Retorno'
                                            : 'Ouvir Minha Própria Voz (Teste)',
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ],
                                  ),
                                ),
                                const PopupMenuItem<String>(
                                  value: 'settings',
                                  child: Row(
                                    children: [
                                      Icon(Icons.tune_rounded,
                                          size: 17, color: VoxColors.textSecondary),
                                      SizedBox(width: 10),
                                      Text('Configurações de Áudio & Vídeo',
                                          style: TextStyle(fontSize: 13)),
                                    ],
                                  ),
                                ),
                              ],
                              child: Container(
                                width: 40,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: (c.voicePttMode || c.voiceLoopback)
                                      ? VoxColors.blurpleTint
                                      : VoxColors.graphiteElevated,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Icons.more_horiz_rounded,
                                  size: 20,
                                  color: (c.voicePttMode || c.voiceLoopback)
                                      ? VoxColors.ominiososGold
                                      : VoxColors.textPrimary,
                                ),
                              ),
                            ),

                            // Wide Crimson Disconnect Pill (Exact Discord Call End Button!)
                            Tooltip(
                              message: 'Desconectar',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => c.leaveVoice(),
                                child: Container(
                                  width: 54,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: VoxColors.crimson,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.call_end_rounded,
                                    color: Colors.white,
                                    size: 21,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      // Bottom-right quick chat toggle icon
                      Tooltip(
                        message: c.voiceSideChatOpen
                            ? 'Fechar chat da call'
                            : 'Abrir chat da call',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: c.toggleVoiceSideChat,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(
                              c.voiceSideChatOpen
                                  ? Icons.chat_bubble_rounded
                                  : Icons.chat_bubble_outline_rounded,
                              size: 19,
                              color: c.voiceSideChatOpen
                                  ? VoxColors.ominiososGold
                                  : VoxColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );

            if (compactMobile && c.voiceSideChatOpen) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  callColumn,
                  sideChatPanel,
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: callColumn),
                if (c.voiceSideChatOpen) sideChatPanel,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTheaterParticipantCard(
    BuildContext context,
    AppController c,
    VoiceDiagnostics diag,
    VoiceParticipant rawPeer, {
    double avatarSize = 74,
  }) {
    final p = c.resolveVoiceParticipant(rawPeer);
    final isError =
        diag.state == VoiceConnectionState.error && p.userId == c.currentUser?.id;
    final activelySpeaking = !isError &&
        p.speaking &&
        !p.muted &&
        diag.state != VoiceConnectionState.connecting;
    final isPlayingSb = c.activeSoundboardEvent?.userId == p.userId;
    final camRenderer = _cameraRendererFor(c, p.userId);
    final peerVolPct = (c.peerVolume(p.userId) * 100).round();

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showPeerVolumeDialog(
        context,
        c,
        p,
        () => openVoiceParticipantProfile(context, c, p),
      ),
      onSecondaryTap: () => showPeerVolumeDialog(
        context,
        c,
        p,
        () => openVoiceParticipantProfile(context, c, p),
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 130),
        decoration: BoxDecoration(
          color: const Color(0xFF101726),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isError
                ? VoxColors.crimson
                : isPlayingSb
                    ? VoxColors.amber
                    : activelySpeaking
                        ? VoxColors.emerald
                        : VoxColors.graphiteBorder.withValues(alpha: 0.7),
            width: (isError || activelySpeaking || isPlayingSb) ? 2.2 : 1.0,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (camRenderer != null)
                RTCVideoView(
                  camRenderer,
                  mirror: p.userId == c.currentUser?.id && c.userPrefs.mirrorLocalCamera,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                )
              else
                Center(
                  child: AvatarWithStatus(
                    name: p.displayName,
                    colorHex: p.avatarColor,
                    photoUrl: p.photoUrl,
                    avatarFrame: p.avatarFrame,
                    size: avatarSize,
                    speaking: activelySpeaking,
                  ),
                ),

              // Bottom-left Discord-style dark name pill
              Positioned(
                left: 12,
                bottom: 11,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (p.muted) ...[
                        const Icon(Icons.mic_off_rounded,
                            size: 14, color: VoxColors.crimson),
                        const SizedBox(width: 5),
                      ],
                      if (p.deafened) ...[
                        const Icon(Icons.headset_off_rounded,
                            size: 14, color: VoxColors.crimson),
                        const SizedBox(width: 5),
                      ],
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 190),
                        child: Text(
                          p.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: VoxColors.ominiososCream,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (p.pttMode) ...[
                        const SizedBox(width: 6),
                        const Text(
                          'PTT',
                          style: TextStyle(
                            color: VoxColors.amber,
                            fontSize: 10,
                            fontFamily: 'JetBrainsMono',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      if (p.userId != c.currentUser?.id && peerVolPct != 100) ...[
                        const SizedBox(width: 6),
                        Text(
                          '$peerVolPct%',
                          style: const TextStyle(
                            color: VoxColors.ominiososGold,
                            fontSize: 10.5,
                            fontFamily: 'JetBrainsMono',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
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

  Widget _buildTheaterGrid(
    BuildContext context,
    AppController c,
    VoiceDiagnostics diag,
    List<VoiceParticipant> participants,
  ) {
    if (participants.isEmpty) {
      return const Center(
        child: Text(
          'Conectando participantes à sala...',
          style: TextStyle(color: VoxColors.textMuted),
        ),
      );
    }

    // Solo in call: Discord-style large 16:9 centered card + companion activity/invite card below!
    if (participants.length == 1) {
      return LayoutBuilder(
        builder: (context, box) {
          final maxCardW = math.min(640.0, box.maxWidth - 44);
          final cardH = math.min((box.maxHeight - 86) * 0.56, maxCardW * 0.54).clamp(160.0, 320.0);
          final promoH = math.min((box.maxHeight - 86) * 0.36, 185.0).clamp(108.0, 185.0);

          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: maxCardW,
                    height: cardH,
                    child: _buildTheaterParticipantCard(
                      context,
                      c,
                      diag,
                      participants.first,
                      avatarSize: 80,
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Companion stage card + action buttons (like Discord's activity banner + Convidar para voz!)
                  Container(
                    width: maxCardW,
                    height: promoH,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A1222),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: VoxColors.libertyPurple.withValues(alpha: 0.45),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: OminiososTopographicBackdrop(
                        lineOpacity: 0.08,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Image.asset(
                                  'assets/images/badrolls_logo.png',
                                  width: 84,
                                  height: 84,
                                  fit: BoxFit.contain,
                                ),
                                const SizedBox(width: 16),
                                Flexible(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Mesa pronta para o ritual',
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: VoxColors.ominiososCream,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        c.selectedServer != null
                                            ? 'Chame aliados com o código ${c.selectedServer!.inviteCode} ou abra a bandeja de dados.'
                                            : 'Abra o chat lateral para rolar dados ou compartilhar links.',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: VoxColors.textSecondary,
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
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      _StagePillButton(
                        icon: Icons.person_add_alt_1_rounded,
                        label: 'Convidar para voz',
                        onTap: () => _copyInviteToClipboard(context, c),
                      ),
                      _StagePillButton(
                        icon: Icons.casino_rounded,
                        label: 'Escolher dados RPG',
                        accentGold: true,
                        onTap: () {
                          if (!c.voiceSideChatOpen) {
                            c.toggleVoiceSideChat();
                          }
                          showBadRollsDiceTrayDialog(context, c, forVoiceSideChat: true);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    // 2 participants: clean large balanced pair
    if (participants.length == 2) {
      return LayoutBuilder(
        builder: (context, box) {
          final widePair = box.maxWidth >= 760;
          if (widePair) {
            final cardW = math.min(460.0, (box.maxWidth - 60) / 2);
            final cardH = (cardW * 0.64).clamp(180.0, 320.0);
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: cardW,
                      height: cardH,
                      child: _buildTheaterParticipantCard(
                          context, c, diag, participants[0],
                          avatarSize: 76),
                    ),
                    const SizedBox(width: 14),
                    SizedBox(
                      width: cardW,
                      height: cardH,
                      child: _buildTheaterParticipantCard(
                          context, c, diag, participants[1],
                          avatarSize: 76),
                    ),
                  ],
                ),
              ),
            );
          }
          final cardW = math.min(540.0, box.maxWidth - 40);
          final cardH = math.min((box.maxHeight - 44) / 2, 250.0).clamp(145.0, 250.0);
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: cardW,
                  height: cardH,
                  child: _buildTheaterParticipantCard(context, c, diag, participants[0],
                      avatarSize: 72),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: cardW,
                  height: cardH,
                  child: _buildTheaterParticipantCard(context, c, diag, participants[1],
                      avatarSize: 72),
                ),
              ],
            ),
          );
        },
      );
    }

    // 3+ participants: responsive 16:9 theater grid
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: participants.length <= 4 ? 460 : 340,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 16 / 10,
      ),
      itemCount: participants.length,
      itemBuilder: (context, idx) => _buildTheaterParticipantCard(
        context,
        c,
        diag,
        participants[idx],
        avatarSize: participants.length <= 4 ? 70 : 58,
      ),
    );
  }

  Widget _buildCinemaStage(
    BuildContext context,
    AppController c,
    _ActiveVideoFeed spotlight,
    List<_ActiveVideoFeed> allFeeds,
    List<VoiceParticipant> participants,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          Expanded(
            flex: _cinemaExpanded ? 10 : 7,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: spotlight.isScreen ? VoxColors.crimson : VoxColors.graphiteBorder,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(11),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RTCVideoView(
                      spotlight.renderer,
                      mirror: spotlight.isLocal &&
                          !spotlight.isScreen &&
                          c.userPrefs.mirrorLocalCamera,
                      objectFit: spotlight.isScreen
                          ? RTCVideoViewObjectFit.RTCVideoViewObjectFitContain
                          : RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                    ),
                    Positioned(
                      left: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (spotlight.isScreen) ...[
                              Container(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: VoxColors.crimson,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'AO VIVO',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ] else ...[
                              const Icon(Icons.videocam_rounded,
                                  size: 15, color: VoxColors.emerald),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              spotlight.isScreen
                                  ? 'Tela de ${spotlight.displayName}'
                                  : 'Câmera de ${spotlight.displayName}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      top: 12,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (spotlight.isLocal && spotlight.isScreen)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: VoxColors.crimson,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                ),
                                onPressed: c.stopVoiceScreenShare,
                                icon: const Icon(Icons.stop_screen_share_rounded, size: 15),
                                label: const Text('Parar Transmissão',
                                    style: TextStyle(fontSize: 11)),
                              ),
                            ),
                          IconButton(
                            tooltip:
                                _cinemaExpanded ? 'Mostrar participantes' : 'Expandir tela',
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black.withValues(alpha: 0.65),
                            ),
                            onPressed: () =>
                                setState(() => _cinemaExpanded = !_cinemaExpanded),
                            icon: Icon(
                              _cinemaExpanded
                                  ? Icons.fullscreen_exit_rounded
                                  : Icons.fullscreen_rounded,
                              color: Colors.white,
                              size: 20,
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
          if (!_cinemaExpanded) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 108,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ...allFeeds.map((feed) {
                    final selected = feed.id == spotlight.id;
                    return Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _selectedSpotlightId = feed.id),
                        child: Container(
                          width: 172,
                          decoration: BoxDecoration(
                            color: const Color(0xFF101726),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? VoxColors.ominiososGold
                                  : VoxColors.graphiteBorder,
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                RTCVideoView(
                                  feed.renderer,
                                  mirror: feed.isLocal &&
                                      !feed.isScreen &&
                                      c.userPrefs.mirrorLocalCamera,
                                  objectFit:
                                      RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                                ),
                                Positioned(
                                  left: 6,
                                  right: 6,
                                  bottom: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.72),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      feed.isScreen
                                          ? '🖥️ ${feed.displayName}'
                                          : '📹 ${feed.displayName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600),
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
                  ...participants
                      .where((p) => _cameraRendererFor(c, p.userId) == null)
                      .map((rawPeer) {
                    final p = c.resolveVoiceParticipant(rawPeer);
                    return Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: SizedBox(
                        width: 154,
                        child: _buildTheaterParticipantCard(
                          context,
                          c,
                          c.voiceDiagnostics,
                          p,
                          avatarSize: 42,
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

void openVoiceParticipantProfile(
  BuildContext context,
  AppController c,
  VoiceParticipant p,
) {
  final isMe = p.userId == c.currentUser?.id;
  if (isMe && c.currentUser != null) {
    final me = c.currentUser!;
    final myMem = c.myMembership;
    showUserProfileDialog(
      context,
      displayName: p.displayName,
      globalDisplayName: me.displayName,
      handle: me.handle,
      avatarColor: me.avatarColor,
      photoUrl: myMem?.serverAvatarUrl ?? me.photoUrl,
      bannerColor: me.bannerColor,
      bannerUrl: myMem?.serverBannerUrl ?? me.bannerUrl,
      bannerStyle: me.bannerStyle,
      profileFlag: me.profileFlag,
      avatarFrame: me.avatarFrame,
      pronouns: me.pronouns,
      bio: me.bio,
      status: me.status,
      statusEmoji: me.statusEmoji,
      customStatus: me.customStatus,
      roleName: myMem?.roleName,
      roleColor: myMem?.roleColor,
      createdAt: me.createdAt,
      trailingAction: ElevatedButton.icon(
        onPressed: () {
          Navigator.pop(context);
          showUserSettingsDialog(context, c);
        },
        icon: const Icon(Icons.edit_outlined, size: 16),
        label: const Text('Personalizar Meu Perfil'),
      ),
    );
    return;
  }

  ServerMember? member;
  for (final m in c.members) {
    if (m.userId == p.userId) {
      member = m;
      break;
    }
  }

  if (member != null) {
    showUserProfileDialog(
      context,
      displayName: member.displayName,
      globalDisplayName: member.globalDisplayName,
      handle: member.handle,
      avatarColor: member.avatarColor,
      photoUrl: member.photoUrl,
      bannerColor: member.bannerColor,
      bannerUrl: member.bannerUrl,
      bannerStyle: member.bannerStyle,
      profileFlag: member.profileFlag,
      avatarFrame: member.avatarFrame,
      pronouns: member.pronouns,
      bio: member.bio,
      status: member.status,
      statusEmoji: member.statusEmoji,
      customStatus: member.customStatus,
      roleName: member.roleName,
      roleColor: member.roleColor,
      createdAt: member.joinedAt,
      trailingAction: buildProfileFriendshipActions(
        context,
        c,
        member.userId,
        member.handle,
      ),
    );
    return;
  }

  final friend = c.friendshipWith(p.userId)?.user;
  if (friend != null) {
    showUserProfileDialog(
      context,
      displayName: friend.displayName,
      handle: friend.handle,
      avatarColor: friend.avatarColor,
      photoUrl: friend.photoUrl,
      bannerColor: friend.bannerColor,
      bannerUrl: friend.bannerUrl,
      bannerStyle: friend.bannerStyle,
      profileFlag: friend.profileFlag,
      avatarFrame: friend.avatarFrame,
      pronouns: friend.pronouns,
      bio: friend.bio,
      status: friend.status,
      statusEmoji: friend.statusEmoji,
      customStatus: friend.customStatus,
      createdAt: friend.createdAt,
      trailingAction: buildProfileFriendshipActions(
        context,
        c,
        friend.id,
        friend.handle,
      ),
    );
    return;
  }

  showUserProfileDialog(
    context,
    displayName: p.displayName,
    handle: p.displayName.toLowerCase().replaceAll(RegExp(r'\s+'), ''),
    avatarColor: p.avatarColor,
    photoUrl: p.photoUrl,
    avatarFrame: p.avatarFrame,
    roleColor: p.roleColor,
    trailingAction: buildProfileFriendshipActions(context, c, p.userId, ''),
  );
}

class _DockIconBtn extends StatelessWidget {
  const _DockIconBtn({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.activeDanger = false,
    this.activeSuccess = false,
    this.activeAccent = false,
    this.activeGold = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool activeDanger;
  final bool activeSuccess;
  final bool activeAccent;
  final bool activeGold;

  @override
  Widget build(BuildContext context) {
    final bg = activeDanger
        ? VoxColors.crimsonSoft
        : activeSuccess
            ? VoxColors.emeraldSoft
            : activeAccent
                ? VoxColors.blurpleTint
                : VoxColors.graphiteElevated;
    final fg = activeDanger
        ? VoxColors.crimson
        : activeSuccess
            ? VoxColors.emerald
            : (activeAccent || activeGold)
                ? VoxColors.ominiososGold
                : VoxColors.textPrimary;

    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          width: 42,
          height: 38,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 20, color: fg),
        ),
      ),
    );
  }
}

class _StagePillButton extends StatelessWidget {
  const _StagePillButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.accentGold = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool accentGold;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        decoration: BoxDecoration(
          color: VoxColors.graphiteSidebar,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: accentGold
                ? VoxColors.ominiososGold.withValues(alpha: 0.45)
                : VoxColors.graphiteBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: accentGold ? VoxColors.ominiososGold : VoxColors.ominiososCream,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: accentGold ? VoxColors.ominiososGold : VoxColors.ominiososCream,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
