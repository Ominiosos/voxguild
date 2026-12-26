import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Picks an image or animated GIF/WebP WITHOUT re-compressing or flattening frames.
Future<({Uint8List bytes, String filename})?> pickRawAnimatedOrStaticMedia() async {
  final picker = ImagePicker();
  // Passing no maxWidth/maxHeight/imageQuality preserves multi-frame .gif and .webp bytes untouched!
  final xfile = await picker.pickImage(source: ImageSource.gallery);
  if (xfile == null) return null;
  final bytes = await xfile.readAsBytes();
  return (bytes: bytes, filename: xfile.name);
}

enum GifAnimPreset {
  neonPulse('Pulso Neon', Icons.bolt_rounded),
  cyberSpin('Órbita Cyber', Icons.track_changes_rounded),
  hypeShake('Hype Vibrante', Icons.local_fire_department_rounded),
  auroraWave('Ondas Aurora', Icons.waves_rounded);

  const GifAnimPreset(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Pure-Dart spec-compliant GIF89a multi-frame encoder with Netscape 2.0 infinite looping
/// and 256-color palette quantization, enabling users to create real animated `.gif` emojis
/// and animated `.gif` profile banners right inside VoxGuild.
class Gif89aEncoder {
  static final Uint8List _paletteRgb = _buildGlobalPalette();

  static Uint8List _buildGlobalPalette() {
    final table = Uint8List(256 * 3);
    // Index 0 = reserved transparent key (0, 0, 0)
    int idx = 1;
    // 6x6x6 RGB web-safe color cube (216 colors -> indices 1..216)
    for (int r = 0; r < 6; r++) {
      for (int g = 0; g < 6; g++) {
        for (int b = 0; b < 6; b++) {
          if (idx >= 217) break;
          table[idx * 3] = r * 51;
          table[idx * 3 + 1] = g * 51;
          table[idx * 3 + 2] = b * 51;
          idx++;
        }
      }
    }
    // Indices 217..255: 39 fine dark-to-light graphite & neon steps
    for (int i = 0; i < 39 && idx < 256; i++) {
      final v = ((i * 255) ~/ 38).clamp(0, 255);
      table[idx * 3] = v;
      table[idx * 3 + 1] = v;
      table[idx * 3 + 2] = (v + 6).clamp(0, 255);
      idx++;
    }
    return table;
  }

  static int _quantizeRgba(int r, int g, int b, int a, {required bool allowTransparency}) {
    if (allowTransparency && a < 90) return 0;
    // Check grayscale / dark graphite ramp for smoother dark surfaces
    if ((r - g).abs() <= 8 && (g - b).abs() <= 10) {
      final step = ((r * 38) / 255.0).round().clamp(0, 38);
      return 217 + step;
    }
    final qr = ((r * 5) / 255.0).round().clamp(0, 5);
    final qg = ((g * 5) / 255.0).round().clamp(0, 5);
    final qb = ((b * 5) / 255.0).round().clamp(0, 5);
    final cubeIdx = 1 + qr * 36 + qg * 6 + qb;
    return cubeIdx.clamp(1, 216);
  }

  /// Encodes RGBA frames (`width * height * 4` bytes each) into an animated looping GIF89a binary.
  static Uint8List encodeFrames({
    required int width,
    required int height,
    required List<Uint8List> rgbaFrames,
    int delayCentiseconds = 8,
    bool transparent = false,
  }) {
    final out = BytesBuilder(copy: false);

    // 1. Header: GIF89a
    out.add(const [0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);

    // 2. Logical Screen Descriptor
    out.addByte(width & 0xFF);
    out.addByte((width >> 8) & 0xFF);
    out.addByte(height & 0xFF);
    out.addByte((height >> 8) & 0xFF);
    out.addByte(0xF7); // GCT=1, 8-bit color res, 256 entries (2^(7+1))
    out.addByte(0x00); // background color index
    out.addByte(0x00); // aspect ratio

    // 3. Global Color Table (768 bytes)
    out.add(_paletteRgb);

    // 4. Netscape 2.0 Infinite Loop Extension
    out.add(const [
      0x21, 0xFF, 0x0B,
      0x4E, 0x45, 0x54, 0x53, 0x43, 0x41, 0x50, 0x45, 0x32, 0x2E, 0x30, // NETSCAPE2.0
      0x03, 0x01, 0x00, 0x00, 0x00,
    ]);

    final pixelCount = width * height;
    final indexed = Uint8List(pixelCount);

    for (final rgba in rgbaFrames) {
      for (int p = 0; p < pixelCount; p++) {
        final base = p * 4;
        indexed[p] = _quantizeRgba(
          rgba[base],
          rgba[base + 1],
          rgba[base + 2],
          rgba[base + 3],
          allowTransparency: transparent,
        );
      }

      // Graphic Control Extension
      // Disposal method 2 (restore to background) when transparent, else 1 (do not dispose)
      final packedGce = transparent ? 0x09 : 0x04;
      out.add([
        0x21,
        0xF9,
        0x04,
        packedGce,
        delayCentiseconds & 0xFF,
        (delayCentiseconds >> 8) & 0xFF,
        0x00, // transparent index 0
        0x00,
      ]);

      // Image Descriptor
      out.add([
        0x2C,
        0x00, 0x00, // left
        0x00, 0x00, // top
        width & 0xFF, (width >> 8) & 0xFF,
        height & 0xFF, (height >> 8) & 0xFF,
        0x00,
      ]);

      // LZW Image Data (minimum code size = 8)
      _writeLzwImageData(out, indexed);
    }

    // 5. GIF Trailer
    out.addByte(0x3B);
    return out.toBytes();
  }

  static void _writeLzwImageData(BytesBuilder out, Uint8List pixels) {
    const int minCodeSize = 8;
    const int clearCode = 256;
    const int endCode = 257;

    out.addByte(minCodeSize);

    int codeSize = 9;
    int nextCode = 258;
    final dict = <int, int>{};

    int bitBuffer = 0;
    int bitCount = 0;
    final subBlock = <int>[];

    void flushSubBlock() {
      if (subBlock.isEmpty) return;
      out.addByte(subBlock.length);
      out.add(Uint8List.fromList(subBlock));
      subBlock.clear();
    }

    void emitCode(int code) {
      bitBuffer |= (code << bitCount);
      bitCount += codeSize;
      while (bitCount >= 8) {
        subBlock.add(bitBuffer & 0xFF);
        if (subBlock.length == 255) {
          flushSubBlock();
        }
        bitBuffer >>= 8;
        bitCount -= 8;
      }
    }

    emitCode(clearCode);

    if (pixels.isNotEmpty) {
      int prefix = pixels[0];
      for (int i = 1; i < pixels.length; i++) {
        final k = pixels[i];
        final key = (prefix << 8) | k;
        final existing = dict[key];
        if (existing != null) {
          prefix = existing;
        } else {
          emitCode(prefix);
          if (nextCode < 4096) {
            dict[key] = nextCode;
            if (nextCode == (1 << codeSize) && codeSize < 12) {
              codeSize++;
            }
            nextCode++;
          } else {
            emitCode(clearCode);
            dict.clear();
            codeSize = 9;
            nextCode = 258;
          }
          prefix = k;
        }
      }
      emitCode(prefix);
    }

    emitCode(endCode);
    if (bitCount > 0) {
      subBlock.add(bitBuffer & 0xFF);
    }
    flushSubBlock();
    out.addByte(0x00); // Block terminator
  }
}

/// Renders procedural animated custom emojis (96x96) and animated banners/stickers (280x96)
/// using Flutter's Canvas and encodes them into real `.gif` binaries!
class GifStudioGenerator {
  static Future<Uint8List> generateAnimatedEmojiGif({
    required String text,
    required Color primaryColor,
    required Color secondaryColor,
    required GifAnimPreset preset,
    int size = 88,
    int frameCount = 10,
  }) async {
    final frames = <Uint8List>[];
    for (int f = 0; f < frameCount; f++) {
      final t = f / frameCount;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      paintStudioFrame(
        canvas: canvas,
        size: Size(size.toDouble(), size.toDouble()),
        t: t,
        text: text,
        primary: primaryColor,
        secondary: secondaryColor,
        preset: preset,
        isBanner: false,
      );
      final picture = recorder.endRecording();
      final img = await picture.toImage(size, size);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      img.dispose();
      frames.add(byteData!.buffer.asUint8List());
    }
    return Gif89aEncoder.encodeFrames(
      width: size,
      height: size,
      rgbaFrames: frames,
      delayCentiseconds: 8,
      transparent: false,
    );
  }

  static Future<Uint8List> generateAnimatedBannerGif({
    required String text,
    required Color primaryColor,
    required Color secondaryColor,
    required GifAnimPreset preset,
    int width = 300,
    int height = 105,
    int frameCount = 12,
  }) async {
    final frames = <Uint8List>[];
    for (int f = 0; f < frameCount; f++) {
      final t = f / frameCount;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      paintStudioFrame(
        canvas: canvas,
        size: Size(width.toDouble(), height.toDouble()),
        t: t,
        text: text,
        primary: primaryColor,
        secondary: secondaryColor,
        preset: preset,
        isBanner: true,
      );
      final picture = recorder.endRecording();
      final img = await picture.toImage(width, height);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      img.dispose();
      frames.add(byteData!.buffer.asUint8List());
    }
    return Gif89aEncoder.encodeFrames(
      width: width,
      height: height,
      rgbaFrames: frames,
      delayCentiseconds: 8,
      transparent: false,
    );
  }

  static void paintStudioFrame({
    required Canvas canvas,
    required Size size,
    required double t,
    required String text,
    required Color primary,
    required Color secondary,
    required GifAnimPreset preset,
    required bool isBanner,
  }) {
    final angle = t * 2 * math.pi;
    final rect = Offset.zero & size;

    // Animated gradient backdrop
    final begin = Alignment(math.cos(angle) * 0.9, math.sin(angle) * 0.9);
    final end = Alignment(-math.cos(angle) * 0.9, -math.sin(angle) * 0.9);
    final darkBg = Color.lerp(primary, const Color(0xFF101218), 0.72)!;
    final darkBg2 = Color.lerp(secondary, const Color(0xFF101218), 0.68)!;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: begin,
          end: end,
          colors: [darkBg, darkBg2],
        ).createShader(rect),
    );

    if (preset == GifAnimPreset.auroraWave || isBanner) {
      for (int w = 0; w < 3; w++) {
        final path = Path()..moveTo(0, size.height);
        final phase = angle + w * 1.3;
        final waveColor = (w.isEven ? primary : secondary).withValues(alpha: 0.34 - w * 0.08);
        for (double x = 0; x <= size.width; x += 6) {
          final normX = x / size.width;
          final y = size.height * (0.48 + w * 0.12) +
              math.sin(normX * math.pi * 2 + phase) * (size.height * 0.16);
          path.lineTo(x, y);
        }
        path
          ..lineTo(size.width, size.height)
          ..close();
        canvas.drawPath(path, Paint()..color = waveColor);
      }
    }

    if (preset == GifAnimPreset.cyberSpin) {
      final center = Offset(size.width / 2, size.height / 2);
      final radius = math.min(size.width, size.height) * 0.41;
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isBanner ? 3.5 : 5.0
        ..shader = SweepGradient(
          startAngle: 0,
          endAngle: math.pi * 2,
          transform: GradientRotation(angle),
          colors: [primary, secondary, Colors.white, primary],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, ringPaint);
    } else if (preset == GifAnimPreset.neonPulse) {
      final pulse = 0.5 + 0.5 * math.sin(angle);
      final borderPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0 + pulse * 3.5
        ..color = Color.lerp(primary, secondary, pulse)!;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect.deflate(4), Radius.circular(isBanner ? 12 : 18)),
        borderPaint,
      );
    }

    final cleanText = text.trim();
    if (cleanText.isNotEmpty) {
      double dx = 0;
      double dy = 0;
      double scale = 1.0;

      switch (preset) {
        case GifAnimPreset.neonPulse:
          scale = 0.92 + 0.14 * (0.5 + 0.5 * math.sin(angle));
          break;
        case GifAnimPreset.cyberSpin:
          dy = math.sin(angle) * 3.5;
          break;
        case GifAnimPreset.hypeShake:
          dx = math.sin(angle * 2) * 3.5;
          dy = math.cos(angle * 3) * 2.5;
          scale = 0.96 + 0.08 * (0.5 + 0.5 * math.cos(angle * 2));
          break;
        case GifAnimPreset.auroraWave:
          dy = math.sin(angle) * 4.0;
          break;
      }

      final baseFontSize = isBanner
          ? (cleanText.length <= 10 ? 26.0 : 19.0)
          : (cleanText.length <= 2
              ? size.width * 0.44
              : cleanText.length <= 4
                  ? size.width * 0.30
                  : size.width * 0.21);

      final tp = TextPainter(
        text: TextSpan(
          text: cleanText,
          style: TextStyle(
            color: Colors.white,
            fontSize: baseFontSize,
            fontWeight: FontWeight.w800,
            fontFamily: 'SpaceGrotesk',
            shadows: [
              Shadow(color: primary, blurRadius: 8),
              const Shadow(color: Colors.black87, offset: Offset(0, 2), blurRadius: 4),
            ],
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: size.width - 8);

      canvas.save();
      canvas.translate(size.width / 2 + dx, size.height / 2 + dy);
      canvas.scale(scale);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
  }
}
