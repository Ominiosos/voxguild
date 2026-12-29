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

    // 1. Screen shares first (auto-prioritized for Spotlight!)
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

    // 2. Webcams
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

  ({Color fg, Color bg, IconData icon, String badgeText}) _headerStyle(VoiceDiagnostics diag) {
    switch (diag.state) {
      case VoiceConnectionState.connecting:
        return (
          fg: VoxColors.amber,
          bg: VoxColors.amber.withValues(alpha: 0.16),
          icon: Icons.sync_rounded,
          badgeText: diag.headline.isEmpty ? 'Conectando...' : diag.headline,
        );
      case VoiceConnectionState.connected:
        final rtt = diag.pingMs != null ? ' • ${diag.pingMs} ms' : '';
        return (
          fg: VoxColors.emerald,
          bg: VoxColors.emeraldSoft,
          icon: Icons.volume_up_rounded,
          badgeText: '${diag.headline.isEmpty ? 'Voz Conectada' : diag.headline}$rtt',
        );
      case VoiceConnectionState.warning:
        return (
          fg: VoxColors.amber,
          bg: VoxColors.amber.withValues(alpha: 0.18),
          icon: Icons.warning_amber_rounded,
          badgeText: diag.headline.isEmpty ? 'Atenção no áudio' : diag.headline,
        );
      case VoiceConnectionState.error:
        return (
          fg: VoxColors.crimson,
          bg: VoxColors.crimsonSoft,
          icon: Icons.error_rounded,
          badgeText: 'ERRO NA VOZ',
        );
      case VoiceConnectionState.disconnected:
        return (
          fg: VoxColors.slate,
          bg: VoxColors.graphiteElevated,
          icon: Icons.volume_off_rounded,
          badgeText: 'Desconectado',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final diag = c.voiceDiagnostics;
    final style = _headerStyle(diag);
    final participants = c.voiceParticipants;
    final micPct = (c.voiceLiveMicLevel / 100.0).clamp(0.0, 1.0);

    final videoFeeds = _collectVideoFeeds(c);
    _ActiveVideoFeed? spotlight;
    if (videoFeeds.isNotEmpty) {
      spotlight = videoFeeds.cast<_ActiveVideoFeed?>().firstWhere(
            (f) => f!.id == _selectedSpotlightId,
            orElse: () => null,
          );
      // Default to any active Screen Share automatically!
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
        color: VoxColors.graphiteDeepest,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compactMobile = constraints.maxWidth < 700;
            final sideChatPanel = Container(
              width: compactMobile ? constraints.maxWidth : 368,
              margin: compactMobile ? EdgeInsets.zero : const EdgeInsets.fromLTRB(0, 10, 10, 10),
              decoration: BoxDecoration(
                color: VoxColors.graphiteChat,
                borderRadius: compactMobile ? BorderRadius.zero : BorderRadius.circular(14),
                border: Border.all(color: VoxColors.graphiteBorder, width: 1.2),
                boxShadow: const [
                  BoxShadow(color: Colors.black38, blurRadius: 20, offset: Offset(-4, 4)),
                ],
              ),
              child: ClipRRect(
                borderRadius: compactMobile ? BorderRadius.zero : BorderRadius.circular(13),
                child: ChatView(
                  controller: c,
                  title: widget.channel.name,
                  subtitle: 'Chat da chamada de voz',
                  forVoiceSideChat: true,
                  onCloseSideChat: c.toggleVoiceSideChat,
                ),
              ),
            );

            final callColumn = Column(
              children: [
                // Header
                Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: VoxColors.graphiteSidebar,
                    border: Border(
                      bottom: BorderSide(
                        color: diag.state == VoiceConnectionState.error
                            ? VoxColors.crimson.withValues(alpha: 0.7)
                            : VoxColors.graphiteBorder,
                        width: diag.state == VoiceConnectionState.error ? 1.5 : 1,
                      ),
                    ),
                  ),
                  child: Row(
                children: [
                  Icon(style.icon, color: style.fg, size: 20),
                  const SizedBox(width: 8),
                  Text(widget.channel.name, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: style.bg,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: style.fg.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (diag.state == VoiceConnectionState.connecting) ...[
                          SizedBox(
                            width: 11,
                            height: 11,
                            child: CircularProgressIndicator(strokeWidth: 2, color: style.fg),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          style.badgeText,
                          style: TextStyle(
                            color: style.fg,
                            fontSize: 11,
                            fontFamily: 'JetBrainsMono',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor:
                              c.voiceSideChatOpen ? VoxColors.onAccent : VoxColors.textPrimary,
                          backgroundColor: c.voiceSideChatOpen
                              ? VoxColors.blurple
                              : VoxColors.graphiteElevated,
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                        ),
                        onPressed: c.toggleVoiceSideChat,
                        icon: Icon(
                          c.voiceSideChatOpen
                              ? Icons.forum_rounded
                              : Icons.chat_bubble_outline_rounded,
                          size: 15,
                        ),
                        label: Text(
                          c.voiceSideChatOpen ? 'Fechar Chat' : 'Ver Chat',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (c.voiceSideChatUnread > 0 && !c.voiceSideChatOpen)
                        Positioned(
                          right: -4,
                          top: -4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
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
                  const SizedBox(width: 6),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: VoxColors.crimson,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    ),
                    onPressed: () => c.leaveVoice(),
                    icon: const Icon(Icons.logout_rounded, size: 15),
                    label: const Text('Sair da Sala',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),

            // Live Soundboard Toast Banner ("🔊 Leruya soltou: 🐭 Rapaz! (Ratinho)")
            if (c.activeSoundboardEvent != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: VoxColors.amber.withValues(alpha: 0.16),
                  border: Border(
                    bottom: BorderSide(color: VoxColors.amber.withValues(alpha: 0.45)),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      c.activeSoundboardEvent!.emoji,
                      style: const TextStyle(fontSize: 18),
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
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: VoxColors.blurpleTint,
                child: Row(
                  children: [
                    Icon(Icons.hearing_rounded, color: VoxColors.blurple, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Modo Teste de Retorno SFU ativo: sua voz está indo até o servidor Go WebRTC e voltando ao seu fone.',
                        style: TextStyle(color: VoxColors.textPrimary, fontSize: 12),
                      ),
                    ),
                    TextButton(
                      onPressed: c.toggleVoiceLoopback,
                      child: const Text('Desativar retorno'),
                    ),
                  ],
                ),
              ),

            if (diag.state == VoiceConnectionState.error ||
                diag.state == VoiceConnectionState.warning)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: diag.state == VoiceConnectionState.error
                      ? const Color(0xFF3A1D22)
                      : const Color(0xFF382E1A),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: diag.state == VoiceConnectionState.error
                        ? VoxColors.crimson
                        : VoxColors.amber,
                    width: 1.5,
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
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            diag.headline,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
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
                      icon: const Icon(Icons.refresh_rounded, size: 15),
                      label: const Text('Reconectar'),
                    ),
                  ],
                ),
              ),

            // Main Body: Cinema Spotlight (when Screen Share or Camera active) + Participants Grid/Strip
            Expanded(
              child: spotlight != null
                  ? _buildCinemaStage(context, c, spotlight, videoFeeds, participants)
                  : _buildParticipantsGrid(c, diag, participants),
            ),

            // PTT Hold Button
            if (c.voicePttMode && diag.state != VoiceConnectionState.error)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GestureDetector(
                  onTapDown: (_) => c.setVoicePttPressed(true),
                  onTapUp: (_) => c.setVoicePttPressed(false),
                  onTapCancel: () => c.setVoicePttPressed(false),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 100),
                    width: 280,
                    height: 48,
                    decoration: BoxDecoration(
                      color: c.voicePttPressed ? VoxColors.emerald : VoxColors.blurple,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          c.voicePttPressed ? Icons.mic_rounded : Icons.touch_app_rounded,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          c.voicePttPressed ? 'TRANSMITINDO VOZ...' : 'SEGURE PARA FALAR (ESPAÇO)',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Live Microphone VU Meter Bar
            Container(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
              color: VoxColors.graphiteSidebar,
              child: Row(
                children: [
                  Icon(
                    c.voiceMuted || !c.voiceMicAvailable ? Icons.mic_off_rounded : Icons.mic_rounded,
                    size: 16,
                    color: c.voiceMuted || !c.voiceMicAvailable
                        ? VoxColors.crimson
                        : (c.voiceLiveMicLevel >= 5 ? VoxColors.emerald : VoxColors.textMuted),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Microfone:',
                    style: TextStyle(color: VoxColors.textMuted, fontSize: 11),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: micPct,
                        minHeight: 6,
                        backgroundColor: VoxColors.graphiteDeepest,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          micPct > 0.05 ? VoxColors.emerald : VoxColors.slate,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 38,
                    child: Text(
                      '${c.voiceLiveMicLevel}%',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: VoxColors.textSecondary,
                        fontSize: 11,
                        fontFamily: 'JetBrainsMono',
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Voice & Video Control Dock
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: BoxDecoration(
                color: VoxColors.graphiteSidebar,
                border: Border(top: BorderSide(color: VoxColors.graphiteBorder)),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  _VoiceDockBtn(
                    icon: (!c.voiceMicAvailable || c.voiceMuted)
                        ? Icons.mic_off_rounded
                        : Icons.mic_rounded,
                    label: !c.voiceMicAvailable
                        ? 'Sem microfone'
                        : c.voiceMuted
                            ? 'Desmutar'
                            : 'Mutar',
                    activeDanger: !c.voiceMicAvailable || c.voiceMuted,
                    onTap: c.toggleVoiceMute,
                  ),
                  _VoiceDockBtn(
                    icon: c.voiceDeafened ? Icons.headset_off_rounded : Icons.headset_rounded,
                    label: c.voiceDeafened ? 'Ouvir áudio' : 'Ensurdecer',
                    activeDanger: c.voiceDeafened,
                    onTap: c.toggleVoiceDeafen,
                  ),
                  _VoiceDockBtn(
                    icon: c.voiceCameraOn ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                    label: c.voiceCameraOn ? 'Fechar Câmera' : 'Abrir Câmera',
                    activeSuccess: c.voiceCameraOn,
                    onTap: c.toggleVoiceCamera,
                  ),
                  _VoiceDockBtn(
                    icon: c.voiceScreenSharing
                        ? Icons.stop_screen_share_rounded
                        : Icons.screen_share_rounded,
                    label: c.voiceScreenSharing ? 'Parar Tela' : 'Compartilhar Tela',
                    activeSuccess: c.voiceScreenSharing,
                    onTap: () {
                      if (c.voiceScreenSharing) {
                        c.stopVoiceScreenShare();
                      } else {
                        promptAndStartScreenShare(context, c);
                      }
                    },
                  ),
                  _VoiceDockBtn(
                    icon: Icons.casino_rounded,
                    label: 'Dados RPG 🎲',
                    onTap: () {
                      if (!c.voiceSideChatOpen) {
                        c.toggleVoiceSideChat();
                      }
                      showBadRollsDiceTrayDialog(context, c, forVoiceSideChat: true);
                    },
                  ),
                  _VoiceDockBtn(
                    icon: Icons.campaign_rounded,
                    label: 'Efeitos 🐭',
                    activeAccent: c.activeSoundboardEvent != null,
                    onTap: () => showSoundboardDialog(context, c),
                  ),
                  _VoiceDockBtn(
                    icon: Icons.forum_outlined,
                    label: c.voiceSideChatOpen ? 'Chat: ON' : 'Chat da Call',
                    activeAccent: c.voiceSideChatOpen,
                    onTap: c.toggleVoiceSideChat,
                  ),
                  _VoiceDockBtn(
                    icon: Icons.radio_button_checked_rounded,
                    label: c.voicePttMode ? 'PTT: ON' : 'Ativar PTT',
                    activeAccent: c.voicePttMode,
                    onTap: c.toggleVoicePttMode,
                  ),
                  _VoiceDockBtn(
                    icon: Icons.hearing_rounded,
                    label: c.voiceLoopback ? 'Retorno SFU: ON' : 'Retorno SFU',
                    activeAccent: c.voiceLoopback,
                    onTap: c.toggleVoiceLoopback,
                  ),
                  _VoiceDockBtn(
                    icon: Icons.tune_rounded,
                    label: 'Áudio & Vídeo',
                    onTap: () => showAudioSettingsDialog(context, c),
                  ),
                  _VoiceDockBtn(
                    icon: Icons.call_end_rounded,
                    label: 'Desconectar',
                    solidDanger: true,
                    onTap: () => c.leaveVoice(),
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

  Widget _buildCinemaStage(
    BuildContext context,
    AppController c,
    _ActiveVideoFeed spotlight,
    List<_ActiveVideoFeed> allFeeds,
    List<VoiceParticipant> participants,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        children: [
          // Main Spotlight Video Player
          Expanded(
            flex: _cinemaExpanded ? 10 : 7,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: spotlight.isScreen ? VoxColors.crimson : VoxColors.blurple,
                  width: 1.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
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
                    // Top overlay badge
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
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
                    // Top-right controls (Expand / Stop if local screen)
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
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                ),
                                onPressed: c.stopVoiceScreenShare,
                                icon: const Icon(Icons.stop_screen_share_rounded, size: 15),
                                label: const Text('Parar Transmissão',
                                    style: TextStyle(fontSize: 11)),
                              ),
                            ),
                          IconButton(
                            tooltip: _cinemaExpanded ? 'Mostrar barra de membros' : 'Expandir palco',
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black.withValues(alpha: 0.65),
                            ),
                            onPressed: () => setState(() => _cinemaExpanded = !_cinemaExpanded),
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

          // Bottom thumbnail strip (other streams + participant tiles)
          if (!_cinemaExpanded) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 112,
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
                          width: 176,
                          decoration: BoxDecoration(
                            color: VoxColors.graphiteSidebar,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected ? VoxColors.blurple : VoxColors.graphiteBorder,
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
                                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                                ),
                                Positioned(
                                  left: 6,
                                  right: 6,
                                  bottom: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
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
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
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
                            child: Container(
                              width: 140,
                            decoration: BoxDecoration(
                              color: VoxColors.graphiteSidebar,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: p.speaking && !p.muted
                                    ? VoxColors.emerald
                                    : VoxColors.graphiteBorder,
                                width: p.speaking && !p.muted ? 2 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AvatarWithStatus(
                                  name: p.displayName,
                                  colorHex: p.avatarColor,
                                  photoUrl: p.photoUrl,
                                  avatarFrame: p.avatarFrame,
                                  size: 44,
                                  speaking: p.speaking && !p.muted,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  p.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: VoxColors.fromHex(
                                      p.roleColor,
                                      fallback: VoxColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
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

  Widget _buildParticipantsGrid(
    AppController c,
    VoiceDiagnostics diag,
    List<VoiceParticipant> participants,
  ) {
    if (participants.isEmpty) {
      return const Center(
        child: Text(
          'Nenhum participante na sala ainda.',
          style: TextStyle(color: VoxColors.textMuted),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(24),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 280,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 1.30,
      ),
      itemCount: participants.length,
      itemBuilder: (context, idx) {
        final p = c.resolveVoiceParticipant(participants[idx]);
        final isError =
            diag.state == VoiceConnectionState.error && p.userId == c.currentUser?.id;
        final activelySpeaking =
            !isError && p.speaking && !p.muted && diag.state != VoiceConnectionState.connecting;
        final isPlayingSb = c.activeSoundboardEvent?.userId == p.userId;
        final camRenderer = _cameraRendererFor(c, p.userId);

        final peerVolPct = (c.peerVolume(p.userId) * 100).round();

        return InkWell(
          borderRadius: BorderRadius.circular(14),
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
            duration: const Duration(milliseconds: 120),
            decoration: BoxDecoration(
              color: VoxColors.graphiteSidebar,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isError
                    ? VoxColors.crimson
                    : isPlayingSb
                        ? VoxColors.amber
                        : activelySpeaking
                            ? VoxColors.emerald
                            : VoxColors.graphiteBorder,
                width: (isError || activelySpeaking || isPlayingSb) ? 2.5 : 1,
              ),
            ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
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
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AvatarWithStatus(
                        name: p.displayName,
                        colorHex: p.avatarColor,
                        photoUrl: p.photoUrl,
                        avatarFrame: p.avatarFrame,
                        size: 66,
                        speaking: activelySpeaking,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        p.displayName,
                        style: TextStyle(
                          color: VoxColors.fromHex(p.roleColor, fallback: VoxColors.textPrimary),
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isError)
                            const Text(
                              'Sem conexão de áudio',
                              style: TextStyle(
                                color: VoxColors.crimson,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          else ...[
                            if (p.muted)
                              const Icon(Icons.mic_off_rounded,
                                  size: 14, color: VoxColors.crimson),
                            if (p.deafened) ...[
                              const SizedBox(width: 4),
                              const Icon(Icons.headset_off_rounded,
                                  size: 14, color: VoxColors.crimson),
                            ],
                            if (p.pttMode) ...[
                              const SizedBox(width: 4),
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
                            if (activelySpeaking) ...[
                              const SizedBox(width: 4),
                              const Text(
                                'Falando',
                                style: TextStyle(
                                  color: VoxColors.emerald,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            if (p.userId != c.currentUser?.id && peerVolPct != 100) ...[
                              const SizedBox(width: 6),
                              Text(
                                '🔊 $peerVolPct%',
                                style: const TextStyle(
                                  color: VoxColors.ominiososGold,
                                  fontSize: 10.5,
                                  fontFamily: 'JetBrainsMono',
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ],
                  ),
                if (camRenderer != null)
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.68),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        p.displayName,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ),
        );
      },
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

class _VoiceDockBtn extends StatelessWidget {
  const _VoiceDockBtn({
    required this.icon,
    required this.label,
    required this.onTap,
    this.activeDanger = false,
    this.activeAccent = false,
    this.activeSuccess = false,
    this.solidDanger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool activeDanger;
  final bool activeAccent;
  final bool activeSuccess;
  final bool solidDanger;

  @override
  Widget build(BuildContext context) {
    final bg = solidDanger
        ? VoxColors.crimson
        : activeDanger
            ? VoxColors.crimsonSoft
            : activeSuccess
                ? VoxColors.emeraldSoft
                : activeAccent
                    ? VoxColors.blurpleTint
                    : VoxColors.graphiteElevated;
    final fg = solidDanger
        ? Colors.white
        : activeDanger
            ? VoxColors.crimson
            : activeSuccess
                ? VoxColors.emerald
                : activeAccent
                    ? VoxColors.blurple
                    : VoxColors.textPrimary;

    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: activeSuccess
                ? Border.all(color: VoxColors.emerald.withValues(alpha: 0.5))
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: fg, size: 19),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}
