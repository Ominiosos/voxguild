import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/config.dart';
import '../core/preferences.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'ominiosos_branding.dart';

Color presenceColor(PresenceStatus status) {
  switch (status) {
    case PresenceStatus.online:
      return VoxColors.emerald;
    case PresenceStatus.idle:
      return VoxColors.amber;
    case PresenceStatus.dnd:
      return VoxColors.crimson;
    case PresenceStatus.offline:
      return VoxColors.slate;
  }
}

/// Authentic Discord sculpted status indicator:
/// - Online: solid green circle
/// - Idle (Ausente): sculpted amber crescent moon
/// - DND (Não Perturbe): crimson circle with horizontal minus bar
/// - Offline/Invisible: slate ring with inner cutout hole
class DiscordStatusBadge extends StatelessWidget {
  const DiscordStatusBadge({
    super.key,
    required this.status,
    this.size = 14,
    this.cutoutColor,
    this.borderWidth = 2.5,
  });

  final PresenceStatus status;
  final double size;
  final Color? cutoutColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final bg = cutoutColor ?? VoxColors.graphiteSidebar;
    final total = size + borderWidth * 2;
    return SizedBox(
      width: total,
      height: total,
      child: CustomPaint(
        painter: _DiscordStatusPainter(
          status: status,
          cutoutColor: bg,
          borderWidth: borderWidth,
        ),
      ),
    );
  }
}

class _DiscordStatusPainter extends CustomPainter {
  const _DiscordStatusPainter({
    required this.status,
    required this.cutoutColor,
    required this.borderWidth,
  });

  final PresenceStatus status;
  final Color cutoutColor;
  final double borderWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2;
    final innerR = (outerR - borderWidth).clamp(2.0, outerR);

    // Outer cutout ring
    canvas.drawCircle(center, outerR, Paint()..color = cutoutColor);

    // Base status fill
    final statusPaint = Paint()
      ..color = presenceColor(status)
      ..isAntiAlias = true;
    canvas.drawCircle(center, innerR, statusPaint);

    final carvePaint = Paint()
      ..color = cutoutColor
      ..isAntiAlias = true;

    switch (status) {
      case PresenceStatus.online:
        break;
      case PresenceStatus.idle:
        // Crescent moon carve-out in upper-left quadrant
        canvas.drawCircle(
          Offset(center.dx - innerR * 0.36, center.dy - innerR * 0.36),
          innerR * 0.78,
          carvePaint,
        );
        break;
      case PresenceStatus.dnd:
        // Horizontal rounded minus bar
        final barW = innerR * 1.28;
        final barH = (innerR * 0.44).clamp(1.6, 6.0);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: center, width: barW, height: barH),
            Radius.circular(barH),
          ),
          carvePaint,
        );
        break;
      case PresenceStatus.offline:
        // Hollow ring center
        canvas.drawCircle(center, innerR * 0.48, carvePaint);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _DiscordStatusPainter oldDelegate) =>
      oldDelegate.status != status ||
      oldDelegate.cutoutColor != cutoutColor ||
      oldDelegate.borderWidth != borderWidth;
}

/// Crisp vector flag renderer so country & guild flags render in full vibrant color
/// on Windows 10/11 (where OS fonts otherwise render plain two-letter regional codes), Android, and iOS.
class ProfileFlagBadge extends StatelessWidget {
  const ProfileFlagBadge({
    super.key,
    required this.flagId,
    this.width = 24,
    this.height = 16,
    this.showLabel = false,
  });

  final String flagId;
  final double width;
  final double height;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final opt = ProfileFlagOption.fromId(flagId);
    if (opt.id.isEmpty || opt.stripes.isEmpty) return const SizedBox.shrink();

    final flagBox = ClipRRect(
      borderRadius: BorderRadius.circular(3.5),
      child: CustomPaint(
        size: Size(width, height),
        painter: _VectorFlagPainter(option: opt),
      ),
    );

    if (!showLabel) return flagBox;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          flagBox,
          const SizedBox(width: 6),
          Text(
            opt.label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _VectorFlagPainter extends CustomPainter {
  const _VectorFlagPainter({required this.option});
  final ProfileFlagOption option;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final id = option.id;
    final c = option.stripes;

    if (id == 'br' && c.length >= 3) {
      // Brazil: green field, yellow diamond, blue globe
      canvas.drawRect(rect, Paint()..color = c[0]);
      final diamond = Path()
        ..moveTo(size.width * 0.5, size.height * 0.12)
        ..lineTo(size.width * 0.88, size.height * 0.5)
        ..lineTo(size.width * 0.5, size.height * 0.88)
        ..lineTo(size.width * 0.12, size.height * 0.5)
        ..close();
      canvas.drawPath(diamond, Paint()..color = c[1]);
      canvas.drawCircle(
        Offset(size.width * 0.5, size.height * 0.5),
        size.height * 0.23,
        Paint()..color = c[2],
      );
      return;
    }

    if (id == 'pt' && c.length >= 3) {
      // Portugal: green hoist + red fly + gold shield circle
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width * 0.4, size.height),
        Paint()..color = c[0],
      );
      canvas.drawRect(
        Rect.fromLTWH(size.width * 0.4, 0, size.width * 0.6, size.height),
        Paint()..color = c[1],
      );
      canvas.drawCircle(
        Offset(size.width * 0.4, size.height * 0.5),
        size.height * 0.22,
        Paint()..color = c[2],
      );
      return;
    }

    if (id == 'jp' && c.length >= 2) {
      canvas.drawRect(rect, Paint()..color = c[0]);
      canvas.drawCircle(
        Offset(size.width * 0.5, size.height * 0.5),
        size.height * 0.28,
        Paint()..color = c[1],
      );
      return;
    }

    if (id == 'us' && c.length >= 3) {
      final stripeH = size.height / 7;
      for (int i = 0; i < 7; i++) {
        canvas.drawRect(
          Rect.fromLTWH(0, i * stripeH, size.width, stripeH),
          Paint()..color = i.isEven ? c[0] : c[1],
        );
      }
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width * 0.46, size.height * 0.55),
        Paint()..color = c[2],
      );
      return;
    }

    if (id == 'kr' && c.length >= 3) {
      canvas.drawRect(rect, Paint()..color = c[0]);
      final r = size.height * 0.27;
      final center = Offset(size.width * 0.5, size.height * 0.5);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r),
        math.pi,
        math.pi,
        true,
        Paint()..color = c[1],
      );
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r),
        0,
        math.pi,
        true,
        Paint()..color = c[2],
      );
      return;
    }

    if (id == 'eu' && c.length >= 2) {
      canvas.drawRect(rect, Paint()..color = c[0]);
      final center = Offset(size.width * 0.5, size.height * 0.5);
      final ringR = size.height * 0.30;
      for (int i = 0; i < 12; i++) {
        final a = (i / 12) * math.pi * 2;
        canvas.drawCircle(
          Offset(center.dx + math.cos(a) * ringR, center.dy + math.sin(a) * ringR),
          1.2,
          Paint()..color = c[1],
        );
      }
      return;
    }

    // Horizontal multi-stripe fallback (Argentina, Rainbow, Cyber, Royal)
    final sh = size.height / c.length;
    for (int i = 0; i < c.length; i++) {
      canvas.drawRect(
        Rect.fromLTWH(0, i * sh, size.width, sh + 0.5),
        Paint()..color = c[i],
      );
    }
    if (id == 'ar') {
      canvas.drawCircle(
        Offset(size.width * 0.5, size.height * 0.5),
        size.height * 0.14,
        Paint()..color = const Color(0xFFF6B40E),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VectorFlagPainter oldDelegate) =>
      oldDelegate.option.id != option.id;
}

/// Renders either an uploaded static/animated GIF banner (`memoryBanner` / `bannerUrl`),
/// an animated waving flag backdrop (`bannerStyle == 'flag_backdrop'`), or procedural animated art!
class AnimatedProfileBanner extends StatefulWidget {
  const AnimatedProfileBanner({
    super.key,
    required this.bannerColor,
    this.bannerUrl,
    this.memoryBanner,
    this.bannerStyle = 'solid',
    this.profileFlag = '',
  });

  final String bannerColor;
  final String? bannerUrl;
  final Uint8List? memoryBanner;
  final String bannerStyle;
  final String profileFlag;

  @override
  State<AnimatedProfileBanner> createState() => _AnimatedProfileBannerState();
}

class _AnimatedProfileBannerState extends State<AnimatedProfileBanner>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  bool get _needsProceduralAnim {
    if (widget.memoryBanner != null) return false;
    if (VoxConfig.resolveMediaUrl(widget.bannerUrl).isNotEmpty) return false;
    return BannerStyleOption.fromId(widget.bannerStyle).animated ||
        (widget.profileFlag.isNotEmpty && widget.bannerStyle == 'solid');
  }

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant AnimatedProfileBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

  void _syncTicker() {
    if (_needsProceduralAnim) {
      _ctrl ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3600),
      )..repeat();
    } else {
      _ctrl?.dispose();
      _ctrl = null;
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = VoxColors.fromHex(widget.bannerColor, fallback: VoxColors.blurple);
    final hsl = HSLColor.fromColor(baseColor);
    final darker = hsl.withLightness((hsl.lightness - 0.16).clamp(0.08, 0.80)).toColor();
    final resolvedUrl = VoxConfig.resolveMediaUrl(widget.bannerUrl);

    if (widget.memoryBanner != null) {
      return Image.memory(widget.memoryBanner!, fit: BoxFit.cover);
    }

    if (resolvedUrl.isNotEmpty) {
      return Image.network(
        resolvedUrl,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _buildFallbackGradient(baseColor, darker),
      );
    }

    if (_ctrl != null) {
      return AnimatedBuilder(
        animation: _ctrl!,
        builder: (_, __) => CustomPaint(
          painter: _ProceduralBannerPainter(
            t: _ctrl!.value,
            baseColor: baseColor,
            darkerColor: darker,
            style: widget.bannerStyle,
            flagOption: ProfileFlagOption.fromId(widget.profileFlag),
          ),
        ),
      );
    }

    return _buildFallbackGradient(baseColor, darker);
  }

  Widget _buildFallbackGradient(Color a, Color b) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [a, b],
            ),
          ),
        ),
        CustomPaint(
          painter: OminiososTopographicPainter(
            primaryColor: VoxColors.ominiososGold.withValues(alpha: 0.14),
            secondaryColor: Colors.white.withValues(alpha: 0.08),
          ),
        ),
      ],
    );
  }
}

class _ProceduralBannerPainter extends CustomPainter {
  const _ProceduralBannerPainter({
    required this.t,
    required this.baseColor,
    required this.darkerColor,
    required this.style,
    required this.flagOption,
  });

  final double t;
  final Color baseColor;
  final Color darkerColor;
  final String style;
  final ProfileFlagOption flagOption;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final phase = t * math.pi * 2;

    // Base surface
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [baseColor, darkerColor],
        ).createShader(rect),
    );

    // Waving flag backdrop when user enabled flag_backdrop OR chose a profile flag!
    if ((style == 'flag_backdrop' || (style == 'solid' && flagOption.stripes.isNotEmpty)) &&
        flagOption.stripes.isNotEmpty) {
      final stripes = flagOption.stripes;
      final bandH = size.height / stripes.length;
      final alpha = style == 'flag_backdrop' ? 0.86 : 0.34;

      for (int s = 0; s < stripes.length; s++) {
        final path = Path();
        final topBase = s * bandH;
        final botBase = (s + 1) * bandH + 2;
        path.moveTo(0, topBase);
        for (double x = 0; x <= size.width; x += 8) {
          final wave = math.sin((x / size.width) * math.pi * 2.4 + phase) * 5.5;
          path.lineTo(x, topBase + wave);
        }
        for (double x = size.width; x >= 0; x -= 8) {
          final wave = math.sin((x / size.width) * math.pi * 2.4 + phase) * 5.5;
          path.lineTo(x, botBase + wave);
        }
        path.close();
        canvas.drawPath(path, Paint()..color = stripes[s].withValues(alpha: alpha));
      }

      // Cloth light/shadow wave ripples
      for (double x = 0; x < size.width; x += 16) {
        final shade = math.sin((x / size.width) * math.pi * 2.4 + phase);
        if (shade > 0) {
          canvas.drawRect(
            Rect.fromLTWH(x, 0, 16, size.height),
            Paint()..color = Colors.white.withValues(alpha: shade * 0.08),
          );
        } else {
          canvas.drawRect(
            Rect.fromLTWH(x, 0, 16, size.height),
            Paint()..color = Colors.black.withValues(alpha: (-shade) * 0.12),
          );
        }
      }

      // Brazil diamond / Japan circle / Portugal emblem overlay on full flag backdrop
      if (style == 'flag_backdrop' && flagOption.id == 'br' && stripes.length >= 3) {
        canvas.drawRect(rect, Paint()..color = stripes[0].withValues(alpha: 0.88));
        final cx = size.width * 0.5;
        final cy = size.height * 0.48 + math.sin(phase) * 3;
        final diamond = Path()
          ..moveTo(cx, cy - size.height * 0.36)
          ..lineTo(cx + size.width * 0.28, cy)
          ..lineTo(cx, cy + size.height * 0.36)
          ..lineTo(cx - size.width * 0.28, cy)
          ..close();
        canvas.drawPath(diamond, Paint()..color = stripes[1].withValues(alpha: 0.92));
        canvas.drawCircle(
          Offset(cx, cy),
          size.height * 0.20,
          Paint()..color = stripes[2].withValues(alpha: 0.95),
        );
      }
      return;
    }

    switch (style) {
      case 'aurora':
      case 'ocean':
        final c1 = style == 'ocean' ? const Color(0xFF00D4FF) : const Color(0xFF23A55A);
        final c2 = style == 'ocean' ? const Color(0xFF5865F2) : const Color(0xFFEB459E);
        for (int i = 0; i < 3; i++) {
          final path = Path()..moveTo(0, size.height);
          for (double x = 0; x <= size.width; x += 6) {
            final y = size.height * (0.35 + i * 0.18) +
                math.sin((x / size.width) * math.pi * 2 + phase + i * 1.2) * 14;
            path.lineTo(x, y);
          }
          path
            ..lineTo(size.width, size.height)
            ..close();
          canvas.drawPath(
            path,
            Paint()..color = (i.isEven ? c1 : c2).withValues(alpha: 0.30 - i * 0.06),
          );
        }
        break;

      case 'synthwave':
        canvas.drawRect(
          rect,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF140926), Color(0xFF3B1254), Color(0xFF831843)],
            ).createShader(rect),
        );
        // Sun
        canvas.drawCircle(
          Offset(size.width * 0.72, size.height * 0.45),
          24,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFD166), Color(0xFFEF476F)],
            ).createShader(rect),
        );
        // Moving perspective grid lines
        final gridPaint = Paint()
          ..color = const Color(0xFF00F5D4).withValues(alpha: 0.35)
          ..strokeWidth = 1.0;
        final horizon = size.height * 0.56;
        canvas.drawLine(Offset(0, horizon), Offset(size.width, horizon), gridPaint);
        for (int i = 0; i < 5; i++) {
          final prog = ((t + i * 0.2) % 1.0);
          final y = horizon + prog * prog * (size.height - horizon);
          canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
        }
        for (double x = -40; x <= size.width + 40; x += 32) {
          canvas.drawLine(
            Offset(size.width * 0.5 + (x - size.width * 0.5) * 0.25, horizon),
            Offset(x, size.height),
            gridPaint,
          );
        }
        break;

      case 'cybergrid':
        final center = Offset(size.width * 0.75, size.height * 0.45);
        for (int r = 1; r <= 3; r++) {
          canvas.drawArc(
            Rect.fromCircle(center: center, radius: r * 20.0),
            phase * (r.isEven ? -1 : 1),
            math.pi * 1.35,
            false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.2
              ..color = Colors.white.withValues(alpha: 0.25),
          );
        }
        break;

      case 'ember':
        canvas.drawRect(
          rect,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Color(0xFF7F1D1D), Color(0xFF1F1215)],
            ).createShader(rect),
        );
        for (int i = 0; i < 14; i++) {
          final seed = i * 37.0;
          final prog = (t + (i / 14.0)) % 1.0;
          final x = ((seed * 19) % size.width) + math.sin(phase + i) * 8;
          final y = size.height * (1.05 - prog);
          canvas.drawCircle(
            Offset(x.clamp(0.0, size.width), y),
            2.0 + (i % 3),
            Paint()..color = const Color(0xFFFF9F1C).withValues(alpha: (1.0 - prog) * 0.75),
          );
        }
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _ProceduralBannerPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.style != style ||
      oldDelegate.baseColor != baseColor ||
      oldDelegate.flagOption.id != flagOption.id;
}

class AvatarWithStatus extends StatelessWidget {
  const AvatarWithStatus({
    super.key,
    required this.name,
    required this.colorHex,
    this.photoUrl,
    this.memoryPhoto,
    this.avatarFrame = 'none',
    this.size = 38,
    this.status,
    this.statusCutoutColor,
    this.speaking = false,
  });

  final String name;
  final String colorHex;
  final String? photoUrl;
  final Uint8List? memoryPhoto;
  final String avatarFrame;
  final double size;
  final PresenceStatus? status;
  final Color? statusCutoutColor;
  final bool speaking;

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'V';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  Widget _buildInitialsFallback(Color bg) {
    return Container(
      width: size,
      height: size,
      color: bg,
      alignment: Alignment.center,
      child: Text(
        _initials,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.37,
          fontFamily: 'SpaceGrotesk',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = VoxColors.fromHex(colorHex);
    final frameOpt = AvatarFrameOption.fromId(avatarFrame);
    final hasFrame = frameOpt.colors.length >= 2;
    final resolvedUrl = VoxConfig.resolveMediaUrl(photoUrl);

    Widget coreAvatar;
    if (memoryPhoto != null) {
      coreAvatar = Image.memory(
        memoryPhoto!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _buildInitialsFallback(bg),
      );
    } else if (resolvedUrl.isNotEmpty) {
      coreAvatar = Image.network(
        resolvedUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _buildInitialsFallback(bg),
      );
    } else {
      coreAvatar = _buildInitialsFallback(bg);
    }

    final ringPad = hasFrame ? (size >= 56 ? 3.5 : 2.4) : 0.0;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: size,
            height: size,
            padding: EdgeInsets.all(ringPad),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: hasFrame
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: frameOpt.colors,
                    )
                  : null,
              color: hasFrame ? null : bg,
              border: speaking ? Border.all(color: VoxColors.emerald, width: 2.5) : null,
              boxShadow: speaking
                  ? const [BoxShadow(color: VoxColors.emeraldSoft, blurRadius: 10, spreadRadius: 2)]
                  : (hasFrame && size >= 44
                      ? [
                          BoxShadow(
                            color: frameOpt.colors.first.withValues(alpha: 0.42),
                            blurRadius: 12,
                            spreadRadius: 1.0,
                          ),
                        ]
                      : null),
            ),
            child: ClipOval(child: coreAvatar),
          ),
          if (hasFrame)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _AvatarDecorationPainter(
                    frameId: frameOpt.id,
                    colors: frameOpt.colors,
                  ),
                ),
              ),
            ),
          if (status != null)
            Positioned(
              right: size >= 56 ? -2 : -3,
              bottom: size >= 56 ? -2 : -3,
              child: DiscordStatusBadge(
                status: status!,
                size: (size * 0.25).clamp(9.0, 18.0),
                borderWidth: size >= 56 ? 3.5 : 2.3,
                cutoutColor: statusCutoutColor ?? VoxColors.graphiteSidebar,
              ),
            ),
        ],
      ),
    );
  }
}

class _AvatarDecorationPainter extends CustomPainter {
  const _AvatarDecorationPainter({required this.frameId, required this.colors});
  final String frameId;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (colors.isEmpty) return;
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final primary = colors.first;
    final secondary = colors.length > 1 ? colors[1] : colors.first;

    // Outer ornamental arc accents
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (size.width * 0.045).clamp(1.4, 3.2)
      ..shader = SweepGradient(colors: [...colors, colors.first])
          .createShader(Rect.fromCircle(center: center, radius: r + 2));

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r + 1.5),
      -math.pi * 0.75,
      math.pi * 0.55,
      false,
      arcPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r + 1.5),
      math.pi * 0.22,
      math.pi * 0.55,
      false,
      arcPaint,
    );

    if (frameId == 'gold' && size.width >= 34) {
      // Mini royal crown crest at 12 o'clock
      final cw = size.width * 0.28;
      final ch = size.width * 0.15;
      final topY = -ch * 0.55;
      final crown = Path()
        ..moveTo(center.dx - cw / 2, topY + ch)
        ..lineTo(center.dx - cw * 0.56, topY + ch * 0.15)
        ..lineTo(center.dx - cw * 0.2, topY + ch * 0.55)
        ..lineTo(center.dx, topY)
        ..lineTo(center.dx + cw * 0.2, topY + ch * 0.55)
        ..lineTo(center.dx + cw * 0.56, topY + ch * 0.15)
        ..lineTo(center.dx + cw / 2, topY + ch)
        ..close();
      canvas.drawPath(crown, Paint()..color = const Color(0xFFFFD54F));
    } else if ((frameId == 'prism' || frameId == 'neon' || frameId == 'cyber') &&
        size.width >= 34) {
      // 4-point star sparkles at upper-right & lower-left
      _drawSparkle(canvas, Offset(center.dx + r * 0.78, center.dy - r * 0.72),
          size.width * 0.11, secondary);
      _drawSparkle(canvas, Offset(center.dx - r * 0.80, center.dy + r * 0.58),
          size.width * 0.08, primary);
    } else if (frameId == 'emerald' && size.width >= 34) {
      final d = size.width * 0.065;
      for (final ang in [-math.pi / 2, 0.0, math.pi]) {
        final pt = Offset(center.dx + math.cos(ang) * (r + 1.5), center.dy + math.sin(ang) * (r + 1.5));
        canvas.drawCircle(pt, d, Paint()..color = secondary);
      }
    }
  }

  void _drawSparkle(Canvas canvas, Offset c, double r, Color color) {
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(p, Paint()..color = Colors.white.withValues(alpha: 0.92));
    canvas.drawCircle(c, r * 0.9, Paint()..color = color.withValues(alpha: 0.35));
  }

  @override
  bool shouldRepaint(covariant _AvatarDecorationPainter oldDelegate) =>
      oldDelegate.frameId != frameId;
}

class UserProfileCard extends StatefulWidget {
  const UserProfileCard({
    super.key,
    required this.displayName,
    required this.handle,
    required this.avatarColor,
    this.globalDisplayName,
    this.serverNameBadge,
    this.photoUrl,
    this.memoryPhoto,
    this.bannerColor = '#5865F2',
    this.themeAccentColor,
    this.bannerUrl,
    this.memoryBanner,
    this.bannerStyle = 'solid',
    this.profileFlag = '',
    this.avatarFrame = 'none',
    this.pronouns = '',
    this.bio = '',
    this.status = PresenceStatus.online,
    this.statusEmoji = '',
    this.customStatus,
    this.roleName,
    this.roleColor,
    this.createdAt,
    this.trailingAction,
    this.onEditAvatar,
    this.onEditBanner,
    this.onEditStatus,
    this.showExampleMessageInput = false,
    this.width = 336,
  });

  final String displayName;
  final String? globalDisplayName;
  final String? serverNameBadge;
  final String handle;
  final String avatarColor;
  final String? photoUrl;
  final Uint8List? memoryPhoto;
  final String bannerColor;
  final String? themeAccentColor;
  final String? bannerUrl;
  final Uint8List? memoryBanner;
  final String bannerStyle;
  final String profileFlag;
  final String avatarFrame;
  final String pronouns;
  final String bio;
  final PresenceStatus status;
  final String statusEmoji;
  final String? customStatus;
  final String? roleName;
  final String? roleColor;
  final DateTime? createdAt;
  final Widget? trailingAction;
  final VoidCallback? onEditAvatar;
  final VoidCallback? onEditBanner;
  final VoidCallback? onEditStatus;
  final bool showExampleMessageInput;
  final double width;

  @override
  State<UserProfileCard> createState() => _UserProfileCardState();
}

class _UserProfileCardState extends State<UserProfileCard> {
  bool _hoverBanner = false;
  bool _hoverAvatar = false;

  @override
  Widget build(BuildContext context) {
    final cleanEmoji = widget.statusEmoji.trim();
    final cleanCustom = (widget.customStatus ?? '').trim();
    final hasCustomStatus = cleanEmoji.isNotEmpty || cleanCustom.isNotEmpty;
    final isEditablePreview = widget.onEditAvatar != null || widget.onEditBanner != null;
    final shownName = widget.displayName.trim().isEmpty ? 'Usuário' : widget.displayName.trim();
    final hasServerNick = widget.globalDisplayName != null &&
        widget.globalDisplayName!.trim().isNotEmpty &&
        widget.globalDisplayName!.trim() != shownName;

    final primaryTone = VoxColors.fromHex(widget.bannerColor);
    final accentTone = VoxColors.fromHex(widget.themeAccentColor ?? widget.avatarColor);
    final cardSurfaceTop = Color.lerp(const Color(0xFF15161A), primaryTone, 0.14)!;
    final cardSurfaceBottom = Color.lerp(const Color(0xFF101114), accentTone, 0.12)!;
    final cutoutSurface = Color.lerp(cardSurfaceTop, cardSurfaceBottom, 0.25)!;
    final sectionSurface = Colors.black.withValues(alpha: 0.34);

    final hasAnimatedOrCustomLook = widget.avatarFrame != 'none' ||
        widget.bannerStyle != 'solid' ||
        (widget.bannerUrl != null && widget.bannerUrl!.isNotEmpty) ||
        widget.memoryBanner != null;

    return Container(
      width: widget.width,
      padding: const EdgeInsets.all(4.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(const Color(0xFF23252B), primaryTone, 0.62)!,
            Color.lerp(const Color(0xFF141519), accentTone, 0.52)!,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [cardSurfaceTop, cardSurfaceBottom],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Clean Unobstructed 120px Banner + Overlapping 84px Avatar + Badge Pill Tray
            SizedBox(
              height: 168,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // 120px Full-Bleed Banner
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: 120,
                    child: MouseRegion(
                      onEnter: (_) => setState(() => _hoverBanner = true),
                      onExit: (_) => setState(() => _hoverBanner = false),
                      cursor: widget.onEditBanner != null
                          ? SystemMouseCursors.click
                          : MouseCursor.defer,
                      child: GestureDetector(
                        onTap: widget.onEditBanner,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            AnimatedProfileBanner(
                              bannerColor: widget.bannerColor,
                              bannerUrl: widget.bannerUrl,
                              memoryBanner: widget.memoryBanner,
                              bannerStyle: widget.bannerStyle,
                              profileFlag: widget.profileFlag,
                            ),
                            // Soft bottom gradient blend into card surface
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: 28,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Colors.black.withValues(alpha: 0.34),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (widget.onEditBanner != null)
                              Positioned(
                                right: 10,
                                top: 10,
                                child: AnimatedOpacity(
                                  duration: const Duration(milliseconds: 140),
                                  opacity: _hoverBanner ? 1.0 : 0.78,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 9, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.62),
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.edit_rounded, color: Colors.white, size: 13),
                                        SizedBox(width: 4),
                                        Text(
                                          'Faixa',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Server context pill on top-left of banner
                  if (widget.serverNameBadge != null && widget.serverNameBadge!.isNotEmpty)
                    Positioned(
                      left: 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.dns_rounded, size: 11, color: Colors.white70),
                            const SizedBox(width: 5),
                            Text(
                              widget.serverNameBadge!,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Badge Pill Tray cleanly aligned below banner on the right
                  Positioned(
                    right: 16,
                    top: 129,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: sectionSurface,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.roleName != null && widget.roleName!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 3),
                              child: Tooltip(
                                message: 'Cargo: ${widget.roleName}',
                                child: Icon(
                                  Icons.workspace_premium_rounded,
                                  size: 16,
                                  color: VoxColors.fromHex(widget.roleColor ?? '#F0B232'),
                                ),
                              ),
                            ),
                          if (hasAnimatedOrCustomLook)
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 3),
                              child: Tooltip(
                                message: 'Selo Oculto BadRolls • Ominiosos',
                                child: Icon(
                                  Icons.visibility_rounded,
                                  size: 15,
                                  color: VoxColors.ominiososGold,
                                ),
                              ),
                            ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 3),
                            child: Tooltip(
                              message: 'Voz WebRTC & Elixir Verificado',
                              child: Icon(
                                Icons.bolt_rounded,
                                size: 16,
                                color: Color(0xFF23A55A),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: Tooltip(
                              message: 'Usuário @${widget.handle}',
                              child: const Icon(
                                Icons.alternate_email_rounded,
                                size: 14,
                                color: Color(0xFF00B0F4),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Overlapping 84px Avatar with thick cutout ring
                  Positioned(
                    left: 16,
                    top: 72,
                    child: MouseRegion(
                      onEnter: (_) => setState(() => _hoverAvatar = true),
                      onExit: (_) => setState(() => _hoverAvatar = false),
                      cursor: widget.onEditAvatar != null
                          ? SystemMouseCursors.click
                          : MouseCursor.defer,
                      child: GestureDetector(
                        onTap: widget.onEditAvatar,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: cutoutSurface,
                            shape: BoxShape.circle,
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              AvatarWithStatus(
                                name: shownName,
                                colorHex: widget.avatarColor,
                                photoUrl: widget.photoUrl,
                                memoryPhoto: widget.memoryPhoto,
                                avatarFrame: widget.avatarFrame,
                                size: 82,
                                status: widget.status,
                                statusCutoutColor: cutoutSurface,
                              ),
                              if (widget.onEditAvatar != null && _hoverAvatar)
                                Container(
                                  width: 82,
                                  height: 82,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.56),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    Icons.camera_alt_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Body: Status Thought-Bubble + Identity + Info Card
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Thought-Bubble Custom Status cleanly placed right under the avatar (never covering banner!)
                  if (hasCustomStatus || (isEditablePreview && widget.onEditStatus != null)) ...[
                    GestureDetector(
                      onTap: widget.onEditStatus,
                      child: MouseRegion(
                        cursor: widget.onEditStatus != null
                            ? SystemMouseCursors.click
                            : MouseCursor.defer,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                          decoration: BoxDecoration(
                            color: sectionSurface,
                            borderRadius: const BorderRadius.only(
                              topLeft: Radius.circular(4),
                              topRight: Radius.circular(14),
                              bottomLeft: Radius.circular(14),
                              bottomRight: Radius.circular(14),
                            ),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (hasCustomStatus) ...[
                                if (cleanEmoji.isNotEmpty) ...[
                                  Text(cleanEmoji, style: const TextStyle(fontSize: 14)),
                                  if (cleanCustom.isNotEmpty) const SizedBox(width: 6),
                                ],
                                if (cleanCustom.isNotEmpty)
                                  Flexible(
                                    child: Text(
                                      cleanCustom,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        height: 1.25,
                                        color: VoxColors.textPrimary,
                                      ),
                                    ),
                                  ),
                              ] else ...[
                                const Icon(Icons.add_circle_outline_rounded,
                                    size: 14, color: VoxColors.textSecondary),
                                const SizedBox(width: 6),
                                const Text(
                                  'Adicionar status personalizado',
                                  style: TextStyle(fontSize: 12, color: VoxColors.textSecondary),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],

                  // Display Name + Inline Country/Guild Flag
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          shownName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            color: VoxColors.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      if (widget.profileFlag.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Tooltip(
                          message: ProfileFlagOption.fromId(widget.profileFlag).label,
                          child: ProfileFlagBadge(
                            flagId: widget.profileFlag,
                            width: 22,
                            height: 15,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),

                  // @handle • globalName • pronouns pill
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '@${widget.handle}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: VoxColors.textSecondary,
                        ),
                      ),
                      if (hasServerNick) ...[
                        const Text('•', style: TextStyle(color: VoxColors.textMuted, fontSize: 12)),
                        Text(
                          widget.globalDisplayName!,
                          style: const TextStyle(fontSize: 12.5, color: VoxColors.textMuted),
                        ),
                      ],
                      if (widget.pronouns.trim().isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            widget.pronouns.trim(),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: VoxColors.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // Unified Info Panel (Sobre Mim, Membro Desde, Cargo)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: sectionSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.bio.trim().isNotEmpty || isEditablePreview) ...[
                          const Text(
                            'Sobre mim',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: VoxColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            widget.bio.trim().isNotEmpty
                                ? widget.bio.trim()
                                : 'Conte um pouco sobre você na seção "Sobre mim"...',
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: widget.bio.trim().isNotEmpty
                                  ? VoxColors.textPrimary
                                  : VoxColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        const Text(
                          'Membro desde',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: VoxColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 10,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.hub_rounded, size: 14, color: VoxColors.blurple),
                                const SizedBox(width: 5),
                                Text(
                                  DateFormat('dd/MM/yyyy')
                                      .format((widget.createdAt ?? DateTime.now()).toLocal()),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: VoxColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            if (widget.serverNameBadge != null &&
                                widget.serverNameBadge!.isNotEmpty) ...[
                              Container(
                                width: 4,
                                height: 4,
                                decoration: const BoxDecoration(
                                  color: VoxColors.textMuted,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.shield_rounded,
                                      size: 13, color: VoxColors.emerald),
                                  const SizedBox(width: 4),
                                  Text(
                                    widget.serverNameBadge!,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: VoxColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                        if (widget.roleName != null && widget.roleName!.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          const Text(
                            'Cargo',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: VoxColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 5),
                          RoleBadge(
                            name: widget.roleName!,
                            colorHex: widget.roleColor ?? '#949BA4',
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (widget.showExampleMessageInput) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: sectionSurface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Enviar mensagem para @${widget.handle}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: VoxColors.textMuted,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.sentiment_satisfied_alt_rounded,
                            size: 18,
                            color: VoxColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (widget.trailingAction != null) ...[
                    const SizedBox(height: 12),
                    SizedBox(width: double.infinity, child: widget.trailingAction!),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showUserProfileDialog(
  BuildContext context, {
  required String displayName,
  required String handle,
  required String avatarColor,
  String? globalDisplayName,
  String? serverNameBadge,
  String? photoUrl,
  String bannerColor = '#5865F2',
  String? bannerUrl,
  String bannerStyle = 'solid',
  String profileFlag = '',
  String avatarFrame = 'none',
  String pronouns = '',
  String bio = '',
  PresenceStatus status = PresenceStatus.online,
  String statusEmoji = '',
  String? customStatus,
  String? roleName,
  String? roleColor,
  DateTime? createdAt,
  Widget? trailingAction,
}) async {
  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fechar perfil',
    barrierColor: Colors.black.withValues(alpha: 0.65),
    transitionDuration: const Duration(milliseconds: 190),
    pageBuilder: (ctx, _, __) => Center(
      child: Material(
        color: Colors.transparent,
        child: UserProfileCard(
          width: 360,
          displayName: displayName,
          globalDisplayName: globalDisplayName,
          serverNameBadge: serverNameBadge,
          handle: handle,
          avatarColor: avatarColor,
          photoUrl: photoUrl,
          bannerColor: bannerColor,
          bannerUrl: bannerUrl,
          bannerStyle: bannerStyle,
          profileFlag: profileFlag,
          avatarFrame: avatarFrame,
          pronouns: pronouns,
          bio: bio,
          status: status,
          statusEmoji: statusEmoji,
          customStatus: customStatus,
          roleName: roleName,
          roleColor: roleColor,
          createdAt: createdAt,
          trailingAction: trailingAction,
        ),
      ),
    ),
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

class RoleBadge extends StatelessWidget {
  const RoleBadge({super.key, required this.name, required this.colorHex});

  final String name;
  final String colorHex;

  @override
  Widget build(BuildContext context) {
    final color = VoxColors.fromHex(colorHex, fallback: VoxColors.textMuted);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        name,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w600,
          fontFamily: 'PlusJakartaSans',
        ),
      ),
    );
  }
}

class ServerRailTile extends StatelessWidget {
  const ServerRailTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.colorHex,
    this.icon,
    this.imageUrl,
    this.assetImagePath,
    this.tooltip,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? colorHex;
  final IconData? icon;
  final String? imageUrl;
  final String? assetImagePath;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final accent = colorHex != null ? VoxColors.fromHex(colorHex) : VoxColors.blurple;
    final bg = selected ? accent : VoxColors.graphiteElevated;
    final fg = selected ? VoxColors.foregroundOn(bg) : VoxColors.textPrimary;
    final resolvedImg = VoxConfig.resolveMediaUrl(imageUrl);

    Widget innerContent;
    if (assetImagePath != null && assetImagePath!.isNotEmpty) {
      innerContent = Padding(
        padding: const EdgeInsets.all(4.5),
        child: Image.asset(assetImagePath!, fit: BoxFit.contain),
      );
    } else if (resolvedImg.isNotEmpty) {
      innerContent = ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Image.network(
          resolvedImg,
          width: 44,
          height: 44,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Text(
            label.length > 3 ? label.substring(0, 3) : label,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w800,
              fontSize: 13,
              fontFamily: 'Raleway',
            ),
          ),
        ),
      );
    } else if (icon != null) {
      innerContent = Icon(
        icon,
        color: selected ? fg : (colorHex != null ? accent : VoxColors.textPrimary),
        size: 21,
      );
    } else {
      innerContent = Text(
        label.length > 3 ? label.substring(0, 3) : label,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w800,
          fontSize: 13,
          fontFamily: 'Raleway',
          letterSpacing: 0.4,
        ),
      );
    }

    final tile = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 72,
        height: 48,
        child: Row(
          children: [
            // Distinct Ominiosos Golden Diamond Sigil instead of Discord's white side pill
            SizedBox(
              width: 12,
              child: Center(
                child: AnimatedScale(
                  scale: selected ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 160),
                  child: Transform.rotate(
                    angle: math.pi / 4,
                    child: Container(
                      width: 6.5,
                      height: 6.5,
                      decoration: BoxDecoration(
                        color: VoxColors.ominiososGold,
                        borderRadius: BorderRadius.circular(1.2),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: assetImagePath != null ? VoxColors.graphiteSidebar : bg,
                borderRadius: BorderRadius.circular(selected ? 11 : 14),
                border: Border.all(
                  color: selected
                      ? VoxColors.ominiososGold
                      : VoxColors.graphiteBorder.withValues(alpha: 0.85),
                  width: selected ? 1.5 : 1.0,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: VoxColors.ominiososGold.withValues(alpha: 0.22),
                          blurRadius: 10,
                        ),
                      ]
                    : null,
              ),
              alignment: Alignment.center,
              child: innerContent,
            ),
          ],
        ),
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, waitDuration: const Duration(milliseconds: 250), child: tile);
    }
    return tile;
  }
}

/// Renders either a Unicode emoji reaction (`🔥 3`) OR a Custom Static/Animated GIF Emoji reaction!
class ReactionChipWidget extends StatelessWidget {
  const ReactionChipWidget({
    super.key,
    required this.reactionKey,
    required this.count,
    required this.reacted,
    required this.onTap,
  });

  final String reactionKey;
  final int count;
  final bool reacted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final parsedCustom = CustomEmojiAsset.parseReactionKey(reactionKey);

    final chip = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
        decoration: BoxDecoration(
          color: reacted ? VoxColors.blurpleTint : VoxColors.graphiteElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: reacted ? VoxColors.blurple : VoxColors.graphiteBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (parsedCustom != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.network(
                  VoxConfig.resolveMediaUrl(parsedCustom.url),
                  width: 18,
                  height: 18,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.emoji_emotions_outlined, size: 15),
                ),
              )
            else
              Text(reactionKey, style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: reacted ? FontWeight.w700 : FontWeight.w500,
                color: reacted ? VoxColors.textPrimary : VoxColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );

    if (parsedCustom != null) {
      return Tooltip(message: ':${parsedCustom.name}:', child: chip);
    }
    return chip;
  }
}

class QuickReactionBar extends StatelessWidget {
  const QuickReactionBar({
    super.key,
    required this.onReact,
    this.customEmojis = const [],
    this.onOpenMorePicker,
  });

  static const emojis = ['🔥', '👍', '❤️', '😂', '🚀', '👀'];
  final void Function(String emojiOrToken) onReact;
  final List<CustomEmojiAsset> customEmojis;
  final VoidCallback? onOpenMorePicker;

  @override
  Widget build(BuildContext context) {
    final topCustom = customEmojis.take(3).toList();
    return Wrap(
      spacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ...topCustom.map(
          (ce) => Tooltip(
            message: ':${ce.name}:',
            child: InkWell(
              onTap: () => onReact(ce.reactionToken),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                child: Image.network(
                  VoxConfig.resolveMediaUrl(ce.imageUrl),
                  width: 19,
                  height: 19,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                ),
              ),
            ),
          ),
        ),
        ...emojis.map(
          (e) => InkWell(
            onTap: () => onReact(e),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
              child: Text(e, style: const TextStyle(fontSize: 15)),
            ),
          ),
        ),
        if (onOpenMorePicker != null)
          Tooltip(
            message: 'Mais Emojis & GIFs Personalizados',
            child: InkWell(
              onTap: onOpenMorePicker,
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: VoxColors.graphiteElevated,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: VoxColors.graphiteBorder),
                ),
                child: const Icon(Icons.add_reaction_outlined,
                    size: 15, color: VoxColors.textSecondary),
              ),
            ),
          ),
      ],
    );
  }
}
