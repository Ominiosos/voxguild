import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme.dart';

/// Official Ominiosos Brandbook Page 20 organic topographic contour lines backdrop.
class OminiososTopographicBackdrop extends StatelessWidget {
  const OminiososTopographicBackdrop({
    super.key,
    required this.child,
    this.lineOpacity = 0.06,
    this.showCornerRings = false,
  });

  final Widget child;
  final double lineOpacity;
  final bool showCornerRings;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: OminiososTopographicPainter(
                primaryColor: VoxColors.ominiososGold.withValues(alpha: lineOpacity),
                secondaryColor: VoxColors.princessBlue.withValues(alpha: lineOpacity * 1.15),
              ),
            ),
          ),
        ),
        if (showCornerRings)
          const Positioned(
            right: -68,
            bottom: -68,
            child: IgnorePointer(
              child: OminiososHypnoRings(size: 210, opacity: 0.22),
            ),
          ),
        child,
      ],
    );
  }
}

class OminiososTopographicPainter extends CustomPainter {
  const OminiososTopographicPainter({
    required this.primaryColor,
    required this.secondaryColor,
  });

  final Color primaryColor;
  final Color secondaryColor;

  @override
  void paint(Canvas canvas, Size size) {
    final goldPen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = primaryColor
      ..isAntiAlias = true;

    final bluePen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = secondaryColor
      ..isAntiAlias = true;

    // Flowing organic topographic elevation isolines
    const lineCount = 11;
    for (int i = 0; i < lineCount; i++) {
      final path = Path();
      final baseY = (size.height / (lineCount - 1)) * i;
      final phase = i * 0.68;
      path.moveTo(0, baseY);
      for (double x = 0; x <= size.width + 24; x += 24) {
        final nx = x / math.max(1.0, size.width);
        final wave1 = math.sin(nx * math.pi * 2.3 + phase) * 26.0;
        final wave2 = math.cos(nx * math.pi * 4.1 - phase * 0.7) * 14.0;
        path.lineTo(x, baseY + wave1 + wave2);
      }
      canvas.drawPath(path, i.isEven ? goldPen : bluePen);
    }

    // Topographic closed contour islands (ridge rings)
    final centers = <Offset>[
      Offset(size.width * 0.18, size.height * 0.26),
      Offset(size.width * 0.82, size.height * 0.72),
    ];
    for (int cIdx = 0; cIdx < centers.length; cIdx++) {
      final c = centers[cIdx];
      for (int r = 1; r <= 4; r++) {
        final rx = r * 34.0;
        final ry = r * 21.0;
        final island = Path();
        for (int s = 0; s <= 36; s++) {
          final a = (s / 36) * math.pi * 2;
          final wobble = 1.0 + 0.14 * math.sin(a * 3 + r + cIdx);
          final px = c.dx + math.cos(a) * rx * wobble;
          final py = c.dy + math.sin(a) * ry * wobble;
          if (s == 0) {
            island.moveTo(px, py);
          } else {
            island.lineTo(px, py);
          }
        }
        island.close();
        canvas.drawPath(island, cIdx == 0 ? goldPen : bluePen);
      }
    }
  }

  @override
  bool shouldRepaint(covariant OminiososTopographicPainter oldDelegate) =>
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.secondaryColor != secondaryColor;
}

/// Official Ominiosos Brandbook Pages 20-22 concentric yellow/black hypnotic support rings.
class OminiososHypnoRings extends StatelessWidget {
  const OminiososHypnoRings({
    super.key,
    this.size = 140,
    this.opacity = 1.0,
  });

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: opacity,
      child: SizedBox(
        width: size,
        height: size,
        child: const CustomPaint(painter: _HypnoRingsPainter()),
      ),
    );
  }
}

class _HypnoRingsPainter extends CustomPainter {
  const _HypnoRingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;
    const rings = 7;
    for (int i = rings; i >= 1; i--) {
      final r = maxR * (i / rings);
      final isGold = i.isOdd;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = isGold ? VoxColors.ominiososGold : VoxColors.ominiososBlack
          ..isAntiAlias = true,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Official `OMINIOƧ0S` Brandbook wordmark with occult vertical-slit eye glyph.
class OminiososWordmark extends StatelessWidget {
  const OminiososWordmark({
    super.key,
    this.fontSize = 13,
    this.showSubtitle = false,
  });

  final double fontSize;
  final bool showSubtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _OccultEyeGlyph(size: fontSize * 1.15),
            const SizedBox(width: 2),
            Text(
              'MINIO',
              style: TextStyle(
                fontFamily: 'Raleway',
                fontWeight: FontWeight.w900,
                fontSize: fontSize,
                letterSpacing: 1.8,
                color: VoxColors.ominiososCream,
              ),
            ),
            Text(
              '20S',
              style: TextStyle(
                fontFamily: 'Raleway',
                fontWeight: FontWeight.w900,
                fontSize: fontSize,
                letterSpacing: 1.5,
                color: VoxColors.ominiososGold,
              ),
            ),
          ],
        ),
        if (showSubtitle)
          Text(
            'DEPARTAMENTO DE CONSPIRAÇÕES LÚDICAS',
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: (fontSize * 0.62).clamp(8.5, 11.0),
              letterSpacing: 0.9,
              color: VoxColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

class _OccultEyeGlyph extends StatelessWidget {
  const _OccultEyeGlyph({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _OccultEyePainter()),
    );
  }
}

class _OccultEyePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final goldStroke = Paint()
      ..color = VoxColors.ominiososGold
      ..style = PaintingStyle.stroke
      ..strokeWidth = (size.width * 0.14).clamp(1.3, 2.4)
      ..isAntiAlias = true;

    canvas.drawCircle(c, r * 0.84, goldStroke);
    final pupil = Path()
      ..moveTo(c.dx, c.dy - r * 0.54)
      ..quadraticBezierTo(c.dx + r * 0.24, c.dy, c.dx, c.dy + r * 0.54)
      ..quadraticBezierTo(c.dx - r * 0.24, c.dy, c.dx, c.dy - r * 0.54)
      ..close();
    canvas.drawPath(pupil, Paint()..color = VoxColors.ominiososGold);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Renders Discord + BadRolls rich markdown:
/// - **bold**, *italic*, ~~strikethrough~~, `inline code`, ```code blocks```
/// - ||spoiler|| (classified Ominiosos black-tape redaction that reveals on tap!)
/// - @mentions highlighted as gold/arcane pills
class BadRollsMarkdownText extends StatefulWidget {
  const BadRollsMarkdownText({
    super.key,
    required this.text,
    this.fontSize = 14,
    this.myHandle,
  });

  final String text;
  final double fontSize;
  final String? myHandle;

  @override
  State<BadRollsMarkdownText> createState() => _BadRollsMarkdownTextState();
}

class _BadRollsMarkdownTextState extends State<BadRollsMarkdownText> {
  final Set<int> _revealedSpoilers = <int>{};

  static final RegExp _tokenPattern = RegExp(
    r'```([\s\S]*?)```'
    r'|\|\|(.+?)\|\|'
    r'|`([^`\n]+)`'
    r'|\*\*(.+?)\*\*'
    r'|~~(.+?)~~'
    r'|\*([^\*\n]+)\*'
    r'|(@[a-zA-Z0-9_.\-]{2,32})'
    r'|(https?://[^\s<]+)',
  );

  @override
  Widget build(BuildContext context) {
    final raw = widget.text;
    if (raw.isEmpty) return const SizedBox.shrink();

    final baseStyle = TextStyle(
      fontFamily: 'PlusJakartaSans',
      color: VoxColors.textPrimary,
      fontSize: widget.fontSize,
      height: 1.45,
    );

    // Fast path when plain text has no markdown/mentions/links
    if (!_tokenPattern.hasMatch(raw)) {
      return SelectableText(raw, style: baseStyle);
    }

    final spans = <InlineSpan>[];
    int cursor = 0;
    int spoilerIdx = 0;

    for (final match in _tokenPattern.allMatches(raw)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: raw.substring(cursor, match.start)));
      }

      if (match.group(1) != null) {
        // Multi-line code block
        final code = match.group(1)!.trim();
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: VoxColors.graphiteDeepest,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: VoxColors.graphiteBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SelectableText(
                      code,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: (widget.fontSize - 1.5).clamp(11.0, 16.0),
                        color: VoxColors.ominiososCream,
                        height: 1.4,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: code));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Trecho copiado para a área de transferência.')),
                      );
                    },
                    child: const Padding(
                      padding: EdgeInsets.only(left: 8),
                      child: Icon(Icons.copy_rounded, size: 14, color: VoxColors.textMuted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      } else if (match.group(2) != null) {
        // ||Spoiler|| classified redaction
        final secret = match.group(2)!;
        final currentIdx = spoilerIdx++;
        final revealed = _revealedSpoilers.contains(currentIdx);
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: GestureDetector(
              onTap: () => setState(() {
                if (revealed) {
                  _revealedSpoilers.remove(currentIdx);
                } else {
                  _revealedSpoilers.add(currentIdx);
                }
              }),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: revealed ? VoxColors.graphiteElevated : VoxColors.ominiososBlack,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: revealed
                          ? VoxColors.graphiteBorder
                          : VoxColors.ominiososGold.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    revealed ? secret : 'CONFIDENCIAL 👁',
                    style: TextStyle(
                      fontFamily: revealed ? 'PlusJakartaSans' : 'JetBrainsMono',
                      fontSize: revealed ? widget.fontSize : (widget.fontSize * 0.82),
                      fontWeight: revealed ? FontWeight.w500 : FontWeight.w700,
                      color: revealed ? VoxColors.textPrimary : VoxColors.ominiososGold,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      } else if (match.group(3) != null) {
        // `inline code`
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: VoxColors.graphiteDeepest,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: VoxColors.graphiteBorder),
              ),
              child: Text(
                match.group(3)!,
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: (widget.fontSize - 1.5).clamp(11.0, 16.0),
                  color: VoxColors.ominiososGold,
                ),
              ),
            ),
          ),
        );
      } else if (match.group(4) != null) {
        // **bold**
        spans.add(
          TextSpan(
            text: match.group(4)!,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        );
      } else if (match.group(5) != null) {
        // ~~strikethrough~~
        spans.add(
          TextSpan(
            text: match.group(5)!,
            style: const TextStyle(
              decoration: TextDecoration.lineThrough,
              color: VoxColors.textMuted,
            ),
          ),
        );
      } else if (match.group(6) != null) {
        // *italic*
        spans.add(
          TextSpan(
            text: match.group(6)!,
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      } else if (match.group(7) != null) {
        // @mention
        final mention = match.group(7)!;
        final isMe = widget.myHandle != null &&
            widget.myHandle!.isNotEmpty &&
            mention.toLowerCase() == '@${widget.myHandle!.toLowerCase()}';
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isMe
                    ? VoxColors.ominiososGold.withValues(alpha: 0.24)
                    : VoxColors.libertyPurple.withValues(alpha: 0.26),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: isMe
                      ? VoxColors.ominiososGold.withValues(alpha: 0.65)
                      : VoxColors.libertyPurple.withValues(alpha: 0.65),
                ),
              ),
              child: Text(
                mention,
                style: TextStyle(
                  fontSize: widget.fontSize * 0.94,
                  fontWeight: FontWeight.w700,
                  color: isMe ? VoxColors.ominiososGold : const Color(0xFFD8B4FE),
                ),
              ),
            ),
          ),
        );
      } else if (match.group(8) != null) {
        // URL
        final url = match.group(8)!;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: url));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Link copiado: $url')),
                );
              },
              child: Text(
                url,
                style: TextStyle(
                  fontSize: widget.fontSize,
                  color: const Color(0xFF60A5FA),
                  decoration: TextDecoration.underline,
                  decorationColor: const Color(0xFF60A5FA),
                ),
              ),
            ),
          ),
        );
      }

      cursor = match.end;
    }

    if (cursor < raw.length) {
      spans.add(TextSpan(text: raw.substring(cursor)));
    }

    return SelectableText.rich(
      TextSpan(style: baseStyle, children: spans),
    );
  }
}
