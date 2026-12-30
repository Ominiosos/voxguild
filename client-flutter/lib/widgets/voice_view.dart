import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../core/theme.dart';
import '../models/lounge_models.dart';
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
import 'voice_lounge_modes.dart';

/// Computed Discord-style responsive stage mosaic geometry for `count` call tiles.
class VoiceStageGridPlan {
  const VoiceStageGridPlan({
    required this.cols,
    required this.rows,
    required this.tileWidth,
    required this.tileHeight,
    required this.rowCounts,
    required this.requiresScroll,
  });

  final int cols;
  final int rows;
  final double tileWidth;
  final double tileHeight;
  final List<int> rowCounts;
  final bool requiresScroll;
}

/// Solves optimal viewport-filling `(cols, rows, tileWidth, tileHeight, rowCounts)`
/// for any number of call tiles (`1..N`) and any stage aspect ratio:
/// - 1 tile: large centered theater rectangle
/// - 2 tiles: 50/50 side-by-side on landscape, 50/50 top/bottom on narrow/portrait
/// - 3 tiles: [2, 1] symmetric triangle (2 on top, 1 centered below) on desktop
/// - 4 tiles: [2, 2] balanced 2x2 grid
/// - 5 tiles: [3, 2] (3 on top, 2 centered below)
/// - 6 tiles: [3, 3]
/// - 7+ tiles: balanced centered rows maximizing tile area without overflow
class VoiceStageLayoutSolver {
  static const double minAspect = 1.18;
  static const double maxAspect = 1.84;

  static VoiceStageGridPlan solve({
    required int count,
    required double availWidth,
    required double availHeight,
    double gap = 12.0,
  }) {
    final safeCount = math.max(1, count);
    final w = math.max(120.0, availWidth);
    final h = math.max(120.0, availHeight);

    if (safeCount == 1) {
      double tw = w;
      double th = h;
      if (tw / th > maxAspect) {
        tw = th * maxAspect;
      } else if (tw / th < minAspect) {
        th = tw / minAspect;
      }
      return VoiceStageGridPlan(
        cols: 1,
        rows: 1,
        tileWidth: tw.floorToDouble(),
        tileHeight: th.floorToDouble(),
        rowCounts: const [1],
        requiresScroll: false,
      );
    }

    int bestCols = 1;
    int bestRows = safeCount;
    double bestW = w;
    double bestH = h / safeCount;
    double bestScore = -1;

    for (int cols = 1; cols <= safeCount; cols++) {
      final rows = (safeCount / cols).ceil();
      // Ensure balanced distribution fits within `cols`
      final maxInRow = (safeCount / rows).ceil();
      if (maxInRow > cols) continue;

      final cellW = (w - gap * (cols - 1)) / cols;
      final cellH = (h - gap * (rows - 1)) / rows;
      if (cellW <= 24 || cellH <= 24) continue;

      double tw = cellW;
      double th = cellH;
      if (tw / th > maxAspect) {
        tw = th * maxAspect;
      } else if (tw / th < minAspect) {
        th = tw / minAspect;
      }

      final area = tw * th;
      // Slight tie-breaker favoring fuller rows (e.g. 2x2 over 3+1 for N=4 when areas tie)
      final emptySlots = (cols * rows) - safeCount;
      final fillBonus = 1.0 - (emptySlots / (cols * rows)) * 0.045;
      final score = area * fillBonus;

      if (score > bestScore) {
        bestScore = score;
        bestCols = cols;
        bestRows = rows;
        bestW = tw;
        bestH = th;
      }
    }

    // Build balanced row distribution (e.g. N=3,rows=2 -> [2, 1]; N=5,rows=2 -> [3, 2]; N=7,rows=3 -> [3, 2, 2])
    final base = safeCount ~/ bestRows;
    final rem = safeCount % bestRows;
    final rowCounts = List<int>.generate(
      bestRows,
      (r) => r < rem ? base + 1 : base,
    );

    // If huge call (e.g. 20+ participants) makes tiles shorter than 96px, enable smooth vertical scroll
    if (bestH < 96.0 && safeCount > 12) {
      final scrollCols = (w / 240.0).floor().clamp(2, 5);
      final scrollRows = (safeCount / scrollCols).ceil();
      final scrollTileW = ((w - gap * (scrollCols - 1)) / scrollCols).floorToDouble();
      final scrollTileH = (scrollTileW / 1.55).clamp(110.0, 180.0).floorToDouble();
      final scrollBase = safeCount ~/ scrollRows;
      final scrollRem = safeCount % scrollRows;
      return VoiceStageGridPlan(
        cols: scrollCols,
        rows: scrollRows,
        tileWidth: scrollTileW,
        tileHeight: scrollTileH,
        rowCounts: List<int>.generate(
          scrollRows,
          (r) => r < scrollRem ? scrollBase + 1 : scrollBase,
        ),
        requiresScroll: true,
      );
    }

    return VoiceStageGridPlan(
      cols: bestCols,
      rows: bestRows,
      tileWidth: bestW.floorToDouble(),
      tileHeight: bestH.floorToDouble(),
      rowCounts: rowCounts,
      requiresScroll: false,
    );
  }
}

class _StageTileEntry {
  const _StageTileEntry.participant({
    required this.id,
    required this.participant,
    this.cameraRenderer,
    required this.isLocal,
  })  : isScreenShare = false,
        screenRenderer = null,
        screenOwnerName = null,
        screenOwnerId = null;

  const _StageTileEntry.screenShare({
    required this.id,
    required this.screenOwnerId,
    required this.screenOwnerName,
    required this.screenRenderer,
    required this.isLocal,
  })  : isScreenShare = true,
        participant = null,
        cameraRenderer = null;

  final String id;
  final bool isScreenShare;
  final bool isLocal;
  final VoiceParticipant? participant;
  final RTCVideoRenderer? cameraRenderer;
  final RTCVideoRenderer? screenRenderer;
  final String? screenOwnerName;
  final String? screenOwnerId;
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
  String? _focusedTileId;
  bool _cinemaHideStrip = false;
  String? _hoveredTileId;

  @override
  void dispose() {
    _kbFocus.dispose();
    super.dispose();
  }

  RTCVideoRenderer? _cameraRendererFor(AppController c, String userId) {
    final vs = c.voiceService;
    if (userId == c.currentUser?.id && vs.cameraOn) {
      return vs.localCameraRenderer;
    }
    return vs.remoteCameraRenderers[userId];
  }

  List<_StageTileEntry> _buildStageEntries(AppController c) {
    final vs = c.voiceService;
    final me = c.currentUser;
    final participants = c.voiceParticipants;
    final nameById = <String, String>{
      for (final p in participants) p.userId: p.displayName,
      if (me != null) me.id: me.displayName,
    };

    final entries = <_StageTileEntry>[];

    // 1. Active Screen Share tiles (live alongside participants in the responsive grid, or focusable!)
    if (vs.screenSharing && vs.localScreenRenderer != null && me != null) {
      entries.add(_StageTileEntry.screenShare(
        id: 'screen:${me.id}',
        screenOwnerId: me.id,
        screenOwnerName: '${me.displayName} (Você)',
        screenRenderer: vs.localScreenRenderer!,
        isLocal: true,
      ));
    }
    vs.remoteScreenRenderers.forEach((uid, renderer) {
      entries.add(_StageTileEntry.screenShare(
        id: 'screen:$uid',
        screenOwnerId: uid,
        screenOwnerName: nameById[uid] ?? 'Participante',
        screenRenderer: renderer,
        isLocal: false,
      ));
    });

    // 2. Participant tiles (each shows live camera inside their rectangle when camera is ON!)
    for (final rawPeer in participants) {
      final p = c.resolveVoiceParticipant(rawPeer);
      entries.add(_StageTileEntry.participant(
        id: 'peer:${p.userId}',
        participant: p,
        cameraRenderer: _cameraRendererFor(c, p.userId),
        isLocal: p.userId == me?.id,
      ));
    }

    return entries;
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
    final entries = _buildStageEntries(c);

    _StageTileEntry? focusedEntry;
    if (_focusedTileId != null) {
      for (final e in entries) {
        if (e.id == _focusedTileId) {
          focusedEntry = e;
          break;
        }
      }
      if (focusedEntry == null) {
        _focusedTileId = null;
      }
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
                // 48px Top Bar (aligned 1:1 with docked Voice Chat header)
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
                      // 3-Mode Room Switcher: Grade (Retângulos) | Mesa (Pôquer/Lugares) | Quadro (Desenho)
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          color: VoxColors.graphiteSidebar,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: VoxColors.graphiteBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ModeSegmentPill(
                              icon: Icons.grid_view_rounded,
                              label: 'Grade',
                              selected: focusedEntry == null &&
                                  c.voiceStageMode == VoiceStageMode.grid,
                              onTap: () {
                                setState(() {
                                  _focusedTileId = null;
                                  _cinemaHideStrip = false;
                                });
                                c.setVoiceStageMode(VoiceStageMode.grid);
                              },
                            ),
                            _ModeSegmentPill(
                              icon: Icons.table_restaurant_rounded,
                              label: 'Mesa',
                              selected: focusedEntry == null &&
                                  c.voiceStageMode == VoiceStageMode.table,
                              onTap: () {
                                setState(() {
                                  _focusedTileId = null;
                                  _cinemaHideStrip = false;
                                });
                                c.setVoiceStageMode(VoiceStageMode.table);
                              },
                            ),
                            _ModeSegmentPill(
                              icon: Icons.draw_rounded,
                              label: 'Quadro',
                              selected: focusedEntry == null &&
                                  c.voiceStageMode == VoiceStageMode.whiteboard,
                              onTap: () {
                                setState(() {
                                  _focusedTileId = null;
                                  _cinemaHideStrip = false;
                                });
                                c.setVoiceStageMode(VoiceStageMode.whiteboard);
                              },
                            ),
                          ],
                        ),
                      ),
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

                // Main Adaptive Stage: Responsive Mosaic (1..N), Poker Table, Whiteboard, or Focused Spotlight
                Expanded(
                  child: focusedEntry != null
                      ? _buildFocusedSpotlightStage(
                          context,
                          c,
                          diag,
                          focusedEntry,
                          entries,
                        )
                      : c.voiceStageMode == VoiceStageMode.table
                          ? PokerTableStageView(controller: c)
                          : c.voiceStageMode == VoiceStageMode.whiteboard
                              ? CollaborativeWhiteboardStageView(controller: c)
                              : _buildResponsiveMosaicStage(context, c, diag, entries),
                ),

                // PTT Hold Pill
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

                // Sleek Bottom Floating Discord-style Control Dock
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Row(
                    children: [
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

  /// Renders any single stage rectangle (Participant Avatar, Participant Live Camera, or Live Screen Share).
  Widget _buildStageTileCard(
    BuildContext context,
    AppController c,
    VoiceDiagnostics diag,
    _StageTileEntry entry, {
    required double tileWidth,
    required double tileHeight,
    bool inThumbnailStrip = false,
    bool isFocused = false,
  }) {
    final avatarDiameter =
        (math.min(tileWidth, tileHeight) * 0.38).clamp(36.0, 96.0);
    final isHovered = _hoveredTileId == entry.id;

    if (entry.isScreenShare && entry.screenRenderer != null) {
      return MouseRegion(
        onEnter: (_) => setState(() => _hoveredTileId = entry.id),
        onExit: (_) {
          if (_hoveredTileId == entry.id) setState(() => _hoveredTileId = null);
        },
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() {
            _focusedTileId = isFocused ? null : entry.id;
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutQuart,
            width: tileWidth,
            height: tileHeight,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isFocused
                    ? VoxColors.ominiososGold
                    : VoxColors.crimson.withValues(alpha: 0.8),
                width: isFocused ? 2.0 : 1.3,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RTCVideoView(
                    entry.screenRenderer!,
                    objectFit:
                        RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                  ),
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: VoxColors.crimson,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'AO VIVO',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          ConstrainedBox(
                            constraints:
                                BoxConstraints(maxWidth: tileWidth * 0.62),
                            child: Text(
                              'Tela de ${entry.screenOwnerName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!inThumbnailStrip && (isHovered || isFocused))
                    Positioned(
                      right: 10,
                      top: 10,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (entry.isLocal)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(7),
                                onTap: c.stopVoiceScreenShare,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: VoxColors.crimson,
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: const Text(
                                    'Parar Tela',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.68),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Icon(
                              isFocused
                                  ? Icons.grid_view_rounded
                                  : Icons.open_in_full_rounded,
                              size: 16,
                              color: Colors.white,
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
    }

    final p = entry.participant!;
    final isError =
        diag.state == VoiceConnectionState.error && p.userId == c.currentUser?.id;
    final activelySpeaking = !isError &&
        p.speaking &&
        !p.muted &&
        diag.state != VoiceConnectionState.connecting;
    final isPlayingSb = c.activeSoundboardEvent?.userId == p.userId;
    final camRenderer = entry.cameraRenderer;
    final peerVolPct = (c.peerVolume(p.userId) * 100).round();

    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredTileId = entry.id),
      onExit: (_) {
        if (_hoveredTileId == entry.id) setState(() => _hoveredTileId = null);
      },
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          if (inThumbnailStrip) {
            setState(() => _focusedTileId = entry.id);
            return;
          }
          showPeerVolumeDialog(
            context,
            c,
            p,
            () => openVoiceParticipantProfile(context, c, p),
          );
        },
        onDoubleTap: () => setState(() {
          _focusedTileId = isFocused ? null : entry.id;
        }),
        onSecondaryTap: () => showPeerVolumeDialog(
          context,
          c,
          p,
          () => openVoiceParticipantProfile(context, c, p),
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutQuart,
          width: tileWidth,
          height: tileHeight,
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
                          : VoxColors.graphiteBorder.withValues(alpha: 0.72),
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
                    mirror: entry.isLocal && c.userPrefs.mirrorLocalCamera,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  )
                else
                  Center(
                    child: AvatarWithStatus(
                      name: p.displayName,
                      colorHex: p.avatarColor,
                      photoUrl: p.photoUrl,
                      avatarFrame: p.avatarFrame,
                      size: avatarDiameter,
                      speaking: activelySpeaking,
                    ),
                  ),

                // Bottom-left Discord-style dark name pill
                Positioned(
                  left: 10,
                  bottom: 10,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: inThumbnailStrip ? 7 : 10,
                      vertical: inThumbnailStrip ? 3.5 : 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.66),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (p.muted) ...[
                          const Icon(Icons.mic_off_rounded,
                              size: 13.5, color: VoxColors.crimson),
                          const SizedBox(width: 5),
                        ],
                        if (p.deafened) ...[
                          const Icon(Icons.headset_off_rounded,
                              size: 13.5, color: VoxColors.crimson),
                          const SizedBox(width: 5),
                        ],
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: math.max(64.0, tileWidth - 52),
                          ),
                          child: Text(
                            p.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: VoxColors.ominiososCream,
                              fontSize: inThumbnailStrip ? 11.5 : 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (!inThumbnailStrip && p.pttMode) ...[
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
                        if (!inThumbnailStrip &&
                            !entry.isLocal &&
                            peerVolPct != 100) ...[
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

                // Top-right optional Focus / Expand button on hover (especially handy when camera is open!)
                if (!inThumbnailStrip && (isHovered || isFocused) && entriesCountgt1(c))
                  Positioned(
                    right: 10,
                    top: 10,
                    child: Tooltip(
                      message: isFocused ? 'Voltar para grade' : 'Focar participante',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(7),
                        onTap: () => setState(() {
                          _focusedTileId = isFocused ? null : entry.id;
                        }),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Icon(
                            isFocused
                                ? Icons.grid_view_rounded
                                : Icons.open_in_full_rounded,
                            size: 15,
                            color: Colors.white,
                          ),
                        ),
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

  bool entriesCountgt1(AppController c) {
    final vs = c.voiceService;
    final screens = (vs.screenSharing ? 1 : 0) + vs.remoteScreenRenderers.length;
    return (c.voiceParticipants.length + screens) > 1;
  }

  /// Dynamic Discord-style viewport-filling mosaic:
  /// - 1 tile: large centered theater rectangle + quick invite/dice pills
  /// - 2 tiles: 50/50 side-by-side (or 50/50 stacked on narrow portrait)
  /// - 3 tiles: 2 on top + 1 centered on bottom (triangle)
  /// - 4 tiles: 2x2
  /// - 5 tiles: 3 on top + 2 centered on bottom
  /// - N tiles: balanced centered rows adapting smoothly to window & chat width!
  Widget _buildResponsiveMosaicStage(
    BuildContext context,
    AppController c,
    VoiceDiagnostics diag,
    List<_StageTileEntry> entries,
  ) {
    if (entries.isEmpty) {
      return const Center(
        child: Text(
          'Conectando participantes à sala...',
          style: TextStyle(color: VoxColors.textMuted),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        const padH = 18.0;
        const padV = 12.0;
        const gap = 12.0;
        final isSolo = entries.length == 1;
        // Reserve 54px underneath when solo so the Convidar/Dados pills sit cleanly below your rectangle
        final soloButtonsAllowance = (isSolo && box.maxHeight > 260) ? 54.0 : 0.0;

        final availW = math.max(120.0, box.maxWidth - padH * 2);
        final availH =
            math.max(120.0, box.maxHeight - padV * 2 - soloButtonsAllowance);

        final plan = VoiceStageLayoutSolver.solve(
          count: entries.length,
          availWidth: availW,
          availHeight: availH,
          gap: gap,
        );

        final rowWidgets = <Widget>[];
        int cursor = 0;
        for (int r = 0; r < plan.rowCounts.length; r++) {
          final countInRow = plan.rowCounts[r];
          final slice = entries.sublist(
            cursor,
            math.min(entries.length, cursor + countInRow),
          );
          cursor += countInRow;

          rowWidgets.add(
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 0; i < slice.length; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  _buildStageTileCard(
                    context,
                    c,
                    diag,
                    slice[i],
                    tileWidth: plan.tileWidth,
                    tileHeight: plan.tileHeight,
                  ),
                ],
              ],
            ),
          );
        }

        final mosaicColumn = Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (int r = 0; r < rowWidgets.length; r++) ...[
              if (r > 0) const SizedBox(height: gap),
              rowWidgets[r],
            ],
            if (isSolo && soloButtonsAllowance > 0) ...[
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
                    icon: Icons.campaign_rounded,
                    label: 'Efeitos Sonoros',
                    accentGold: true,
                    onTap: () => showSoundboardDialog(context, c),
                  ),
                ],
              ),
            ],
          ],
        );

        if (plan.requiresScroll) {
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: padH, vertical: padV),
            child: Center(child: mosaicColumn),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: padH, vertical: padV),
          child: Center(child: mosaicColumn),
        );
      },
    );
  }

  /// Focused Cinema Spotlight when the user clicks to expand a specific Screen Share, Camera, or Participant.
  Widget _buildFocusedSpotlightStage(
    BuildContext context,
    AppController c,
    VoiceDiagnostics diag,
    _StageTileEntry focused,
    List<_StageTileEntry> allEntries,
  ) {
    final others = allEntries.where((e) => e.id != focused.id).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, spotBox) => Stack(
                children: [
                  _buildStageTileCard(
                    context,
                    c,
                    diag,
                    focused,
                    tileWidth: spotBox.maxWidth,
                    tileHeight: spotBox.maxHeight,
                    isFocused: true,
                  ),
                  if (others.isNotEmpty)
                    Positioned(
                      right: 52,
                      top: 10,
                      child: Tooltip(
                        message: _cinemaHideStrip
                            ? 'Mostrar tira de participantes'
                            : 'Tela cheia no palco',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(7),
                          onTap: () =>
                              setState(() => _cinemaHideStrip = !_cinemaHideStrip),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Icon(
                              _cinemaHideStrip
                                  ? Icons.fullscreen_exit_rounded
                                  : Icons.fullscreen_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (!_cinemaHideStrip && others.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 106,
              child: Center(
                child: ListView.separated(
                  shrinkWrap: true,
                  scrollDirection: Axis.horizontal,
                  itemCount: others.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, idx) => _buildStageTileCard(
                    context,
                    c,
                    diag,
                    others[idx],
                    tileWidth: 168,
                    tileHeight: 106,
                    inThumbnailStrip: true,
                  ),
                ),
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
      avatarFrame: friend.profileFlag == '' ? friend.avatarFrame : friend.avatarFrame,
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

class _ModeSegmentPill extends StatelessWidget {
  const _ModeSegmentPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutQuart,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? VoxColors.ominiososGold : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? VoxColors.ominiososBlack : VoxColors.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: selected ? VoxColors.ominiososBlack : VoxColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
