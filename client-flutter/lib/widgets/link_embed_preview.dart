import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../core/theme.dart';

/// Safely launches an external http/https URL in the user's default browser on Desktop,
/// falling back cleanly to clipboard copy on mobile sandboxes without url_launcher.
Future<void> openExternalUrl(BuildContext context, String rawUrl) async {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) {
    return;
  }
  final safeUrl = uri.toString();

  if (!kIsWeb) {
    try {
      if (Platform.isWindows) {
        await Process.run('rundll32', ['url.dll,FileProtocolHandler', safeUrl]);
        return;
      } else if (Platform.isMacOS) {
        await Process.run('open', [safeUrl]);
        return;
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [safeUrl]);
        return;
      }
    } catch (_) {}
  }

  await Clipboard.setData(ClipboardData(text: safeUrl));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Link copiado: $safeUrl')),
    );
  }
}

class _YouTubeOEmbedMeta {
  const _YouTubeOEmbedMeta({
    required this.title,
    required this.authorName,
  });

  final String title;
  final String authorName;
}

class _XPostEmbedMeta {
  const _XPostEmbedMeta({
    required this.authorName,
    required this.authorHandle,
    required this.text,
    this.avatarUrl,
    this.photoUrl,
    this.createdLabel,
  });

  final String authorName;
  final String authorHandle;
  final String text;
  final String? avatarUrl;
  final String? photoUrl;
  final String? createdLabel;
}

/// Renders Discord-style rich link embeds (YouTube video cards, X/Twitter post cards,
/// inline direct image/GIF URLs, and external domain cards) below chat messages.
class MessageLinkEmbeds extends StatelessWidget {
  const MessageLinkEmbeds({
    super.key,
    required this.text,
    this.hasUploadedImage = false,
  });

  final String text;
  final bool hasUploadedImage;

  static final RegExp _urlRegex = RegExp(r'https?://[^\s<>")\]]+');

  static List<String> extractUrls(String raw) {
    if (!raw.contains('http')) return const [];
    final seen = <String>{};
    final out = <String>[];
    for (final m in _urlRegex.allMatches(raw)) {
      var u = m.group(0) ?? '';
      while (u.endsWith('.') || u.endsWith(',') || u.endsWith(';') || u.endsWith('!')) {
        u = u.substring(0, u.length - 1);
      }
      if (u.isNotEmpty && seen.add(u)) {
        out.add(u);
        if (out.length >= 2) break;
      }
    }
    return out;
  }

  static String? extractYouTubeId(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host == 'youtu.be' || host.endsWith('.youtu.be')) {
      final seg = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : '';
      return _validYtId(seg);
    }
    if (host.contains('youtube.com')) {
      final v = uri.queryParameters['v'];
      if (v != null && _validYtId(v) != null) return v;
      if (uri.pathSegments.length >= 2 &&
          (uri.pathSegments[0] == 'shorts' ||
              uri.pathSegments[0] == 'embed' ||
              uri.pathSegments[0] == 'live')) {
        return _validYtId(uri.pathSegments[1]);
      }
    }
    return null;
  }

  static String? _validYtId(String raw) {
    final clean = raw.trim();
    return RegExp(r'^[a-zA-Z0-9_-]{8,15}$').hasMatch(clean) ? clean : null;
  }

  static ({String user, String statusId})? extractXPost(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host != 'x.com' &&
        !host.endsWith('.x.com') &&
        host != 'twitter.com' &&
        !host.endsWith('.twitter.com')) {
      return null;
    }
    if (uri.pathSegments.length >= 3 && uri.pathSegments[1] == 'status') {
      final user = uri.pathSegments[0];
      final id = uri.pathSegments[2];
      if (RegExp(r'^\d+$').hasMatch(id)) {
        return (user: user, statusId: id);
      }
    }
    return null;
  }

  static bool isDirectImageUrl(Uri uri) {
    final p = uri.path.toLowerCase();
    return p.endsWith('.png') ||
        p.endsWith('.jpg') ||
        p.endsWith('.jpeg') ||
        p.endsWith('.gif') ||
        p.endsWith('.webp');
  }

  @override
  Widget build(BuildContext context) {
    final urls = extractUrls(text);
    if (urls.isEmpty) return const SizedBox.shrink();

    final cards = <Widget>[];
    for (final rawUrl in urls) {
      final uri = Uri.tryParse(rawUrl);
      if (uri == null || uri.host.isEmpty) continue;

      final ytId = extractYouTubeId(uri);
      if (ytId != null) {
        cards.add(_YouTubeEmbedCard(url: rawUrl, videoId: ytId));
        continue;
      }

      final xPost = extractXPost(uri);
      if (xPost != null) {
        cards.add(_XPostEmbedCard(
          url: rawUrl,
          user: xPost.user,
          statusId: xPost.statusId,
        ));
        continue;
      }

      if (!hasUploadedImage && isDirectImageUrl(uri)) {
        cards.add(_DirectImageUrlCard(url: rawUrl));
        continue;
      }
    }

    if (cards.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            cards[i],
          ],
        ],
      ),
    );
  }
}

class _EmbedHttpPool {
  static final http.Client client = http.Client();
  static final Map<String, _YouTubeOEmbedMeta> ytCache = {};
  static final Map<String, _XPostEmbedMeta> xCache = {};
}

class _YouTubeEmbedCard extends StatefulWidget {
  const _YouTubeEmbedCard({required this.url, required this.videoId});
  final String url;
  final String videoId;

  @override
  State<_YouTubeEmbedCard> createState() => _YouTubeEmbedCardState();
}

class _YouTubeEmbedCardState extends State<_YouTubeEmbedCard> {
  _YouTubeOEmbedMeta? _meta;

  @override
  void initState() {
    super.initState();
    _meta = _EmbedHttpPool.ytCache[widget.videoId];
    if (_meta == null) {
      _fetchMeta();
    }
  }

  @override
  void didUpdateWidget(covariant _YouTubeEmbedCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoId != widget.videoId) {
      _meta = _EmbedHttpPool.ytCache[widget.videoId];
      if (_meta == null) _fetchMeta();
    }
  }

  Future<void> _fetchMeta() async {
    try {
      final oembedUri = Uri.parse(
        'https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=${widget.videoId}&format=json',
      );
      final resp = await _EmbedHttpPool.client
          .get(oembedUri)
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200 && resp.body.isNotEmpty) {
        final j = jsonDecode(resp.body);
        if (j is Map) {
          final loaded = _YouTubeOEmbedMeta(
            title: (j['title'] ?? 'Vídeo no YouTube').toString(),
            authorName: (j['author_name'] ?? 'YouTube').toString(),
          );
          _EmbedHttpPool.ytCache[widget.videoId] = loaded;
          if (mounted) setState(() => _meta = loaded);
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final thumbUrl = 'https://i.ytimg.com/vi/${widget.videoId}/hqdefault.jpg';
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 348),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => openExternalUrl(context, widget.url),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: VoxColors.graphiteBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF0033).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: const Color(0xFFFF0033).withValues(alpha: 0.45),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.play_arrow_rounded,
                            size: 13, color: Color(0xFFFF4D6D)),
                        SizedBox(width: 3),
                        Text(
                          'YouTube',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFFF8FA3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_meta != null && _meta!.authorName.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _meta!.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: VoxColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _meta?.title ?? 'Assistir no YouTube',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF60A5FA),
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        thumbUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: VoxColors.graphiteDeepest,
                          alignment: Alignment.center,
                          child: const Icon(Icons.ondemand_video_rounded,
                              color: VoxColors.textMuted, size: 32),
                        ),
                      ),
                      Center(
                        child: Container(
                          width: 46,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                            ),
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 24,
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

class _XPostEmbedCard extends StatefulWidget {
  const _XPostEmbedCard({
    required this.url,
    required this.user,
    required this.statusId,
  });

  final String url;
  final String user;
  final String statusId;

  @override
  State<_XPostEmbedCard> createState() => _XPostEmbedCardState();
}

class _XPostEmbedCardState extends State<_XPostEmbedCard> {
  _XPostEmbedMeta? _meta;

  @override
  void initState() {
    super.initState();
    _meta = _EmbedHttpPool.xCache[widget.statusId];
    if (_meta == null) {
      _fetchPost();
    }
  }

  Future<void> _fetchPost() async {
    try {
      final apiUri = Uri.parse(
        'https://api.fxtwitter.com/${widget.user}/status/${widget.statusId}',
      );
      final resp = await _EmbedHttpPool.client
          .get(apiUri)
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200 && resp.body.isNotEmpty) {
        final root = jsonDecode(resp.body);
        if (root is Map && root['tweet'] is Map) {
          final tw = root['tweet'] as Map;
          final author = (tw['author'] is Map) ? tw['author'] as Map : const {};
          String? photo;
          if (tw['media'] is Map && (tw['media'] as Map)['photos'] is List) {
            final photos = (tw['media'] as Map)['photos'] as List;
            if (photos.isNotEmpty && photos.first is Map) {
              photo = (photos.first as Map)['url']?.toString();
            }
          }
          final loaded = _XPostEmbedMeta(
            authorName: (author['name'] ?? widget.user).toString(),
            authorHandle: (author['screen_name'] ?? widget.user).toString(),
            avatarUrl: author['avatar_url']?.toString(),
            text: (tw['text'] ?? '').toString(),
            photoUrl: photo,
            createdLabel: tw['created_at']?.toString(),
          );
          _EmbedHttpPool.xCache[widget.statusId] = loaded;
          if (mounted) setState(() => _meta = loaded);
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final m = _meta;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 348),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => openExternalUrl(context, widget.url),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: VoxColors.graphiteBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (m?.avatarUrl != null && m!.avatarUrl!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ClipOval(
                        child: Image.network(
                          m.avatarUrl!,
                          width: 22,
                          height: 22,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Text(
                      m != null
                          ? '${m.authorName} (@${m.authorHandle})'
                          : '@${widget.user}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: VoxColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              if (m != null && m.text.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  m.text,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: VoxColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
              if (m?.photoUrl != null && m!.photoUrl!.isNotEmpty) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: Image.network(
                      m.photoUrl!,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 7),
              const Row(
                children: [
                  Text(
                    '𝕏',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: VoxColors.textMuted,
                    ),
                  ),
                  SizedBox(width: 5),
                  Text(
                    'X • Abrir publicação',
                    style: TextStyle(
                      fontSize: 11,
                      color: VoxColors.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DirectImageUrlCard extends StatelessWidget {
  const _DirectImageUrlCard({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => openExternalUrl(context, url),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340, maxHeight: 260),
          child: Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}
