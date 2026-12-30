import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../models/lounge_models.dart';
import '../models/models.dart';
import '../state/app_controller.dart';
import 'badrolls_features.dart';
import 'common_widgets.dart';
import 'ominiosos_branding.dart';
import 'voice_view.dart';

// ============================================================================
// MODE 2: INTERACTIVE POKER / CONCLAVE TABLE WITH 8 CHOOSABLE SEATS
// ============================================================================

class PokerTableStageView extends StatelessWidget {
  const PokerTableStageView({
    super.key,
    required this.controller,
  });

  final AppController controller;

  // 8 normalized anchor positions (0..1) around the oval table perimeter:
  // 0: Top-Left, 1: Top-Center, 2: Top-Right, 3: Right-End,
  // 4: Bottom-Right, 5: Bottom-Center, 6: Bottom-Left, 7: Left-End
  static const List<Offset> _seatAnchors = [
    Offset(0.24, 0.14),
    Offset(0.50, 0.11),
    Offset(0.76, 0.14),
    Offset(0.89, 0.50),
    Offset(0.76, 0.86),
    Offset(0.50, 0.89),
    Offset(0.24, 0.86),
    Offset(0.11, 0.50),
  ];

  static const List<String> _seatLabels = [
    'Topo Esq.',
    'Cabeceira Norte',
    'Topo Dir.',
    'Ponta Leste',
    'Base Dir.',
    'Cabeceira Sul',
    'Base Esq.',
    'Ponta Oeste',
  ];

  RTCVideoRenderer? _cameraFor(AppController c, String userId) {
    final vs = c.voiceService;
    if (userId == c.currentUser?.id && vs.cameraOn) {
      return vs.localCameraRenderer;
    }
    return vs.remoteCameraRenderers[userId];
  }

  Map<int, VoiceParticipant> _assignParticipantsToSeats(AppController c) {
    final assigned = <int, VoiceParticipant>{};
    final unassigned = <VoiceParticipant>[];

    // 1. Place participants who explicitly picked a seat (0..7)
    for (final raw in c.voiceParticipants) {
      final p = c.resolveVoiceParticipant(raw);
      final chosen = c.voiceSeatByUser[p.userId];
      if (chosen != null &&
          chosen >= 0 &&
          chosen < _seatAnchors.length &&
          !assigned.containsKey(chosen)) {
        assigned[chosen] = p;
      } else {
        unassigned.add(p);
      }
    }

    // 2. Place remaining participants into balanced default seats (South, North, West, East...)
    const preferredOrder = [5, 1, 7, 3, 6, 2, 4, 0];
    for (final p in unassigned) {
      for (final slot in preferredOrder) {
        if (!assigned.containsKey(slot)) {
          assigned[slot] = p;
          break;
        }
      }
    }
    return assigned;
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final seated = _assignParticipantsToSeats(c);
    final myId = c.currentUser?.id;

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final h = box.maxHeight;
        final seatW = (w * 0.175).clamp(112.0, 178.0);
        final seatH = (h * 0.205).clamp(84.0, 122.0);
        final tableW = (w * 0.54).clamp(220.0, 620.0);
        final tableH = (h * 0.44).clamp(140.0, 320.0);

        return Stack(
          alignment: Alignment.center,
          children: [
            // Central Sculpted Oval Poker / Conclave Table
            Container(
              width: tableW,
              height: tableH,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(tableH),
                color: const Color(0xFF14111E),
                border: Border.all(
                  color: VoxColors.ominiososGold.withValues(alpha: 0.55),
                  width: 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.72),
                    blurRadius: 34,
                    spreadRadius: 4,
                    offset: const Offset(0, 14),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(11),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(tableH),
                  color: const Color(0xFF0A1D1B),
                  border: Border.all(
                    color: VoxColors.ominiososGold.withValues(alpha: 0.25),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(tableH),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Positioned.fill(
                        child: OminiososTopographicBackdrop(
                          lineOpacity: 0.07,
                          child: SizedBox.expand(),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const OminiososMonogram(height: 26, opacity: 0.55),
                          const SizedBox(height: 8),
                          Text(
                            c.activeVoiceChannel?.name ?? 'Mesa da Sala',
                            style: TextStyle(
                              fontFamily: 'Raleway',
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: VoxColors.ominiososCream.withValues(alpha: 0.75),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Clique em qualquer cadeira livre para trocar de lugar',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              color: VoxColors.textSecondary.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 8 Interactive Seats Positioned Around the Table
            for (int i = 0; i < _seatAnchors.length; i++)
              Positioned(
                left: (_seatAnchors[i].dx * w - seatW / 2).clamp(8.0, math.max(8.0, w - seatW - 8)),
                top: (_seatAnchors[i].dy * h - seatH / 2).clamp(6.0, math.max(6.0, h - seatH - 6)),
                width: seatW,
                height: seatH,
                child: seated.containsKey(i)
                    ? _SeatedParticipantCard(
                        controller: c,
                        participant: seated[i]!,
                        isMe: seated[i]!.userId == myId,
                        cameraRenderer: _cameraFor(c, seated[i]!.userId),
                        seatLabel: _seatLabels[i],
                      )
                    : _EmptyTableSeatSlot(
                        label: _seatLabels[i],
                        onSitHere: () => c.selectVoiceTableSeat(i),
                      ),
              ),
          ],
        );
      },
    );
  }
}

class _SeatedParticipantCard extends StatelessWidget {
  const _SeatedParticipantCard({
    required this.controller,
    required this.participant,
    required this.isMe,
    required this.seatLabel,
    this.cameraRenderer,
  });

  final AppController controller;
  final VoiceParticipant participant;
  final bool isMe;
  final String seatLabel;
  final RTCVideoRenderer? cameraRenderer;

  @override
  Widget build(BuildContext context) {
    final p = participant;
    final speaking = p.speaking && !p.muted;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showPeerVolumeDialog(
        context,
        controller,
        p,
        () => openVoiceParticipantProfile(context, controller, p),
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          color: const Color(0xFF101829),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: speaking
                ? VoxColors.emerald
                : (isMe
                    ? VoxColors.ominiososGold.withValues(alpha: 0.65)
                    : VoxColors.graphiteBorder),
            width: speaking ? 2.3 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: speaking
                  ? VoxColors.emerald.withValues(alpha: 0.25)
                  : Colors.black.withValues(alpha: 0.45),
              blurRadius: 12,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (cameraRenderer != null)
                RTCVideoView(
                  cameraRenderer!,
                  mirror: isMe && controller.userPrefs.mirrorLocalCamera,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                )
              else
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: AvatarWithStatus(
                      name: p.displayName,
                      colorHex: p.avatarColor,
                      photoUrl: p.photoUrl,
                      avatarFrame: p.avatarFrame,
                      size: 46,
                      speaking: speaking,
                    ),
                  ),
                ),
              Positioned(
                left: 6,
                right: 6,
                bottom: 5,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (p.muted) ...[
                        const Icon(Icons.mic_off_rounded,
                            size: 12, color: VoxColors.crimson),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          isMe ? '${p.displayName} (Você)' : p.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: VoxColors.ominiososCream,
                          ),
                        ),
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
}

class _EmptyTableSeatSlot extends StatefulWidget {
  const _EmptyTableSeatSlot({
    required this.label,
    required this.onSitHere,
  });

  final String label;
  final VoidCallback onSitHere;

  @override
  State<_EmptyTableSeatSlot> createState() => _EmptyTableSeatSlotState();
}

class _EmptyTableSeatSlotState extends State<_EmptyTableSeatSlot> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onSitHere,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            color: _hovered
                ? VoxColors.graphiteElevated.withValues(alpha: 0.85)
                : VoxColors.graphiteSidebar.withValues(alpha: 0.42),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _hovered
                  ? VoxColors.ominiososGold
                  : VoxColors.graphiteBorder.withValues(alpha: 0.55),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.event_seat_outlined,
                size: 20,
                color: _hovered ? VoxColors.ominiososGold : VoxColors.textMuted,
              ),
              const SizedBox(height: 4),
              Text(
                _hovered ? 'Sentar aqui' : widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _hovered ? VoxColors.ominiososGold : VoxColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// MODE 3: REAL-TIME MULTIPLAYER COLLABORATIVE WHITEBOARD ("QUADRO EM BRANCO")
// ============================================================================

enum _BoardTool { pen, highlighter, text }

class CollaborativeWhiteboardStageView extends StatefulWidget {
  const CollaborativeWhiteboardStageView({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  State<CollaborativeWhiteboardStageView> createState() =>
      _CollaborativeWhiteboardStageViewState();
}

class _CollaborativeWhiteboardStageViewState
    extends State<CollaborativeWhiteboardStageView> {
  _BoardTool _tool = _BoardTool.pen;
  String _selectedColorHex = '#FFF8E2';
  double _strokeWidth = 3.5;
  List<Offset> _activePoints = [];
  bool _uploadingPhoto = false;

  static const List<String> _palette = [
    '#FFF8E2',
    '#FFC400',
    '#1FD18A',
    '#E5394B',
    '#38BDF8',
    '#A855F7',
    '#FB923C',
  ];

  Future<void> _promptAddTextNote(Offset normPos) async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VoxColors.graphiteSidebar,
        title: const Text('Escrever nota no Quadro', style: TextStyle(fontSize: 16)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'Digite seu texto ou ideia...',
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Fixar no Quadro'),
          ),
        ],
      ),
    );
    if (text != null && text.trim().isNotEmpty) {
      widget.controller.addWhiteboardNote(
        text.trim(),
        _selectedColorHex,
        x: normPos.dx,
        y: normPos.dy,
      );
    }
  }

  Future<void> _pickAndPastePhoto() async {
    if (_uploadingPhoto) return;
    final picked = await pickAnyBadRollsAttachment();
    if (picked == null) return;
    final lower = picked.filename.toLowerCase();
    if (!lower.endsWith('.png') &&
        !lower.endsWith('.jpg') &&
        !lower.endsWith('.jpeg') &&
        !lower.endsWith('.gif') &&
        !lower.endsWith('.webp')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Escolha uma imagem (PNG, JPG, GIF ou WEBP).')),
        );
      }
      return;
    }

    setState(() => _uploadingPhoto = true);
    try {
      await widget.controller.uploadAndPlaceWhiteboardImage(
        picked.bytes,
        picked.filename,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Falha ao colar foto: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: Column(
        children: [
          // Top Whiteboard Toolbar + Speaking Participants Strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: VoxColors.graphiteSidebar,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: VoxColors.graphiteBorder),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _BoardToolButton(
                  icon: Icons.edit_rounded,
                  label: 'Caneta',
                  selected: _tool == _BoardTool.pen,
                  onTap: () => setState(() {
                    _tool = _BoardTool.pen;
                    _strokeWidth = 3.5;
                  }),
                ),
                _BoardToolButton(
                  icon: Icons.brush_rounded,
                  label: 'Marca-texto',
                  selected: _tool == _BoardTool.highlighter,
                  onTap: () => setState(() {
                    _tool = _BoardTool.highlighter;
                    _strokeWidth = 14.0;
                  }),
                ),
                _BoardToolButton(
                  icon: Icons.sticky_note_2_outlined,
                  label: 'Texto',
                  selected: _tool == _BoardTool.text,
                  onTap: () => setState(() => _tool = _BoardTool.text),
                ),
                _BoardToolButton(
                  icon: _uploadingPhoto
                      ? Icons.hourglass_top_rounded
                      : Icons.add_photo_alternate_outlined,
                  label: _uploadingPhoto ? 'Enviando...' : 'Colar Foto',
                  selected: false,
                  onTap: _pickAndPastePhoto,
                ),
                Container(width: 1, height: 22, color: VoxColors.graphiteBorder),
                // Color Swatches
                for (final hex in _palette)
                  GestureDetector(
                    onTap: () => setState(() => _selectedColorHex = hex),
                    child: Container(
                      width: 21,
                      height: 21,
                      decoration: BoxDecoration(
                        color: VoxColors.fromHex(hex),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _selectedColorHex == hex
                              ? Colors.white
                              : Colors.black54,
                          width: _selectedColorHex == hex ? 2.4 : 1.0,
                        ),
                      ),
                    ),
                  ),
                Container(width: 1, height: 22, color: VoxColors.graphiteBorder),
                IconButton(
                  tooltip: 'Desfazer meu último traço',
                  visualDensity: VisualDensity.compact,
                  onPressed: c.undoMyLastWhiteboardItem,
                  icon: const Icon(Icons.undo_rounded,
                      size: 18, color: VoxColors.textSecondary),
                ),
                IconButton(
                  tooltip: 'Limpar quadro inteiro',
                  visualDensity: VisualDensity.compact,
                  onPressed: c.clearWhiteboard,
                  icon: const Icon(Icons.delete_sweep_outlined,
                      size: 18, color: VoxColors.crimson),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Live Shared Canvas
          Expanded(
            child: LayoutBuilder(
              builder: (context, canvasBox) {
                final cw = math.max(1.0, canvasBox.maxWidth);
                final ch = math.max(1.0, canvasBox.maxHeight);

                Offset toNorm(Offset local) => Offset(
                      (local.dx / cw).clamp(0.0, 1.0),
                      (local.dy / ch).clamp(0.0, 1.0),
                    );

                return Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D1422),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: VoxColors.graphiteBorder),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Subtle dot grid background
                        const CustomPaint(painter: _WhiteboardGridPainter()),

                        // Freehand Gesture Layer
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: _tool == _BoardTool.text
                              ? (d) => _promptAddTextNote(toNorm(d.localPosition))
                              : null,
                          onPanStart: _tool == _BoardTool.text
                              ? null
                              : (d) {
                                  setState(() {
                                    _activePoints = [toNorm(d.localPosition)];
                                  });
                                },
                          onPanUpdate: _tool == _BoardTool.text
                              ? null
                              : (d) {
                                  final pt = toNorm(d.localPosition);
                                  if (_activePoints.isEmpty ||
                                      (_activePoints.last - pt).distance > 0.0025) {
                                    setState(() {
                                      _activePoints = [..._activePoints, pt];
                                    });
                                  }
                                },
                          onPanEnd: _tool == _BoardTool.text
                              ? null
                              : (_) {
                                  if (_activePoints.isNotEmpty) {
                                    c.addWhiteboardStroke(
                                      colorHex: _selectedColorHex,
                                      strokeWidth: _strokeWidth,
                                      points: _activePoints,
                                      isHighlighter:
                                          _tool == _BoardTool.highlighter,
                                    );
                                    setState(() => _activePoints = []);
                                  }
                                },
                          child: CustomPaint(
                            painter: _WhiteboardStrokesPainter(
                              strokes: c.whiteboardStrokes,
                              activePoints: _activePoints,
                              activeColor: VoxColors.fromHex(_selectedColorHex),
                              activeWidth: _strokeWidth,
                              activeHighlighter: _tool == _BoardTool.highlighter,
                            ),
                          ),
                        ),

                        // Shared Pasted/Uploaded Photos (Draggable!)
                        for (final img in c.whiteboardImages)
                          Positioned(
                            left: img.x * cw,
                            top: img.y * ch,
                            child: GestureDetector(
                              onPanUpdate: (d) {
                                c.moveWhiteboardImage(
                                  img.id,
                                  img.x + d.delta.dx / cw,
                                  img.y + d.delta.dy / ch,
                                );
                              },
                              child: Container(
                                width: (cw * img.widthFactor).clamp(110.0, 320.0),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: VoxColors.ominiososGold.withValues(alpha: 0.6),
                                  ),
                                  boxShadow: const [
                                    BoxShadow(color: Colors.black54, blurRadius: 12),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: Image.network(
                                    VoxConfig.resolveMediaUrl(img.imageUrl),
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: Icon(Icons.broken_image_outlined,
                                          color: VoxColors.textMuted),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // Shared Sticky Text Notes (Draggable!)
                        for (final note in c.whiteboardNotes)
                          Positioned(
                            left: note.x * cw,
                            top: note.y * ch,
                            child: GestureDetector(
                              onPanUpdate: (d) {
                                c.moveWhiteboardNote(
                                  note.id,
                                  note.x + d.delta.dx / cw,
                                  note.y + d.delta.dy / ch,
                                );
                              },
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 230),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 11, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: VoxColors.graphiteSidebar
                                        .withValues(alpha: 0.94),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: VoxColors.fromHex(note.colorHex),
                                      width: 1.4,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(color: Colors.black45, blurRadius: 10),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        note.text,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: VoxColors.fromHex(note.colorHex),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        note.authorName,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: VoxColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // Top-right mini participants overlay so you always see who's talking!
                        Positioned(
                          right: 10,
                          top: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(color: VoxColors.graphiteBorder),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: c.voiceParticipants.take(6).map((raw) {
                                final p = c.resolveVoiceParticipant(raw);
                                return Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 3),
                                  child: Tooltip(
                                    message: p.displayName,
                                    child: AvatarWithStatus(
                                      name: p.displayName,
                                      colorHex: p.avatarColor,
                                      photoUrl: p.photoUrl,
                                      avatarFrame: p.avatarFrame,
                                      size: 26,
                                      speaking: p.speaking && !p.muted,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),

                        if (c.whiteboardStrokes.isEmpty &&
                            c.whiteboardNotes.isEmpty &&
                            c.whiteboardImages.isEmpty &&
                            _activePoints.isEmpty)
                          IgnorePointer(
                            child: Center(
                              child: Text(
                                _tool == _BoardTool.text
                                    ? 'Clique em qualquer ponto do quadro para escrever uma nota'
                                    : 'Arraste o mouse/dedo para desenhar ao vivo com todo mundo na call, ou clique em Colar Foto',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: VoxColors.textMuted.withValues(alpha: 0.65),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BoardToolButton extends StatelessWidget {
  const _BoardToolButton({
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
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? VoxColors.ominiososGold : VoxColors.graphiteElevated,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? VoxColors.ominiososBlack : VoxColors.textPrimary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? VoxColors.ominiososBlack : VoxColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WhiteboardGridPainter extends CustomPainter {
  const _WhiteboardGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()
      ..color = const Color(0xFF223354).withValues(alpha: 0.45)
      ..style = PaintingStyle.fill;
    const step = 28.0;
    for (double y = 20; y < size.height; y += step) {
      for (double x = 20; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.1, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _WhiteboardStrokesPainter extends CustomPainter {
  const _WhiteboardStrokesPainter({
    required this.strokes,
    required this.activePoints,
    required this.activeColor,
    required this.activeWidth,
    required this.activeHighlighter,
  });

  final List<WhiteboardStroke> strokes;
  final List<Offset> activePoints;
  final Color activeColor;
  final double activeWidth;
  final bool activeHighlighter;

  void _drawNormalizedPoints(
    Canvas canvas,
    Size size,
    List<Offset> pts,
    Color color,
    double width,
    bool highlighter,
  ) {
    if (pts.isEmpty) return;
    final paint = Paint()
      ..color = highlighter ? color.withValues(alpha: 0.36) : color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;

    if (pts.length == 1) {
      final p = Offset(pts.first.dx * size.width, pts.first.dy * size.height);
      canvas.drawCircle(p, width / 2, Paint()..color = paint.color);
      return;
    }

    final path = Path()
      ..moveTo(pts.first.dx * size.width, pts.first.dy * size.height);
    for (int i = 1; i < pts.length; i++) {
      final prev = Offset(pts[i - 1].dx * size.width, pts[i - 1].dy * size.height);
      final curr = Offset(pts[i].dx * size.width, pts[i].dy * size.height);
      final mid = Offset((prev.dx + curr.dx) / 2, (prev.dy + curr.dy) / 2);
      path.quadraticBezierTo(prev.dx, prev.dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx * size.width, pts.last.dy * size.height);
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      _drawNormalizedPoints(
        canvas,
        size,
        s.points,
        VoxColors.fromHex(s.colorHex),
        s.strokeWidth,
        s.isHighlighter,
      );
    }
    if (activePoints.isNotEmpty) {
      _drawNormalizedPoints(
        canvas,
        size,
        activePoints,
        activeColor,
        activeWidth,
        activeHighlighter,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WhiteboardStrokesPainter oldDelegate) =>
      oldDelegate.strokes != strokes ||
      oldDelegate.activePoints != activePoints ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.activeWidth != activeWidth;
}
