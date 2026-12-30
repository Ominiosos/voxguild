import 'package:flutter/material.dart';

/// Available dynamic views inside any live Voice Call room:
/// - [grid]: Responsive Discord-style rectangles (50/50, 2+1 triangle, 2x2, 3+2...)
/// - [table]: Interactive oval Poker / Lounge Table with 8 choosable seats around the perimeter
/// - [whiteboard]: Real-time multiplayer collaborative Whiteboard (draw, sticky text, paste photos)
enum VoiceStageMode { grid, table, whiteboard }

class WhiteboardStroke {
  const WhiteboardStroke({
    required this.id,
    required this.authorId,
    required this.colorHex,
    required this.strokeWidth,
    required this.points,
    this.isHighlighter = false,
  });

  final String id;
  final String authorId;
  final String colorHex;
  final double strokeWidth;
  /// Normalized coordinates in `0.0..1.0` so drawings align across all monitor sizes.
  final List<Offset> points;
  final bool isHighlighter;

  Map<String, dynamic> toJson() => {
        'id': id,
        'authorId': authorId,
        'colorHex': colorHex,
        'strokeWidth': strokeWidth,
        'isHighlighter': isHighlighter,
        'points': points
            .map((p) => [
                  (p.dx * 10000).round() / 10000.0,
                  (p.dy * 10000).round() / 10000.0,
                ])
            .toList(),
      };

  factory WhiteboardStroke.fromJson(Map<String, dynamic> j) {
    final rawPts = j['points'];
    final pts = <Offset>[];
    if (rawPts is List) {
      for (final item in rawPts) {
        if (item is List && item.length >= 2) {
          final dx = (item[0] is num) ? (item[0] as num).toDouble() : 0.0;
          final dy = (item[1] is num) ? (item[1] as num).toDouble() : 0.0;
          pts.add(Offset(dx.clamp(0.0, 1.0), dy.clamp(0.0, 1.0)));
        }
      }
    }
    return WhiteboardStroke(
      id: (j['id'] ?? '').toString(),
      authorId: (j['authorId'] ?? '').toString(),
      colorHex: (j['colorHex'] ?? '#FFC400').toString(),
      strokeWidth: (j['strokeWidth'] is num)
          ? (j['strokeWidth'] as num).toDouble().clamp(1.5, 24.0)
          : 3.5,
      isHighlighter: j['isHighlighter'] == true,
      points: pts,
    );
  }
}

class WhiteboardNote {
  const WhiteboardNote({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.text,
    required this.colorHex,
    required this.x,
    required this.y,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String text;
  final String colorHex;
  final double x; // 0..1
  final double y; // 0..1

  WhiteboardNote copyWithPosition(double nx, double ny) => WhiteboardNote(
        id: id,
        authorId: authorId,
        authorName: authorName,
        text: text,
        colorHex: colorHex,
        x: nx.clamp(0.02, 0.88),
        y: ny.clamp(0.02, 0.86),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'authorId': authorId,
        'authorName': authorName,
        'text': text,
        'colorHex': colorHex,
        'x': x,
        'y': y,
      };

  factory WhiteboardNote.fromJson(Map<String, dynamic> j) => WhiteboardNote(
        id: (j['id'] ?? '').toString(),
        authorId: (j['authorId'] ?? '').toString(),
        authorName: (j['authorName'] ?? 'Participante').toString(),
        text: (j['text'] ?? '').toString(),
        colorHex: (j['colorHex'] ?? '#FFC400').toString(),
        x: (j['x'] is num) ? (j['x'] as num).toDouble().clamp(0.0, 0.95) : 0.35,
        y: (j['y'] is num) ? (j['y'] as num).toDouble().clamp(0.0, 0.95) : 0.35,
      );
}

class WhiteboardImageItem {
  const WhiteboardImageItem({
    required this.id,
    required this.authorId,
    required this.imageUrl,
    required this.x,
    required this.y,
    this.widthFactor = 0.24,
  });

  final String id;
  final String authorId;
  final String imageUrl;
  final double x; // 0..1
  final double y; // 0..1
  final double widthFactor;

  WhiteboardImageItem copyWithPosition(double nx, double ny) => WhiteboardImageItem(
        id: id,
        authorId: authorId,
        imageUrl: imageUrl,
        x: nx.clamp(0.01, 0.85),
        y: ny.clamp(0.01, 0.82),
        widthFactor: widthFactor,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'authorId': authorId,
        'imageUrl': imageUrl,
        'x': x,
        'y': y,
        'widthFactor': widthFactor,
      };

  factory WhiteboardImageItem.fromJson(Map<String, dynamic> j) => WhiteboardImageItem(
        id: (j['id'] ?? '').toString(),
        authorId: (j['authorId'] ?? '').toString(),
        imageUrl: (j['imageUrl'] ?? '').toString(),
        x: (j['x'] is num) ? (j['x'] as num).toDouble().clamp(0.0, 0.9) : 0.3,
        y: (j['y'] is num) ? (j['y'] as num).toDouble().clamp(0.0, 0.9) : 0.28,
        widthFactor: (j['widthFactor'] is num)
            ? (j['widthFactor'] as num).toDouble().clamp(0.12, 0.55)
            : 0.24,
      );
}
