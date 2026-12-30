import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';

class VoxConfig {
  static const String appName = 'BadRolls';
  static const String appTagline = 'Roll For Your Life';
  static const String companyName = 'Ominiosos';
  static const String appVersion = '1.0.6';
  static const int appBuildNumber = 22;
  static const String publicDownloadPortalUrl = 'https://voxguild-ominiosos.netlify.app';

  static const String _envApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://voxguild-api.onrender.com',
  );

  static const String _kServerUrlPrefKey = 'voxguild_server_base_url';

  static String _apiBaseUrl = _envApiBaseUrl;

  static String get apiBaseUrl => _apiBaseUrl;

  static String get wsBaseUrl {
    final uri = Uri.tryParse(_apiBaseUrl);
    if (uri == null || uri.host.isEmpty) {
      return 'ws://localhost:4000/socket/websocket';
    }
    final wsScheme = uri.scheme == 'https' ? 'wss' : 'ws';
    final portPart = uri.hasPort ? ':${uri.port}' : '';
    return '$wsScheme://${uri.host}$portPart/socket/websocket';
  }

  static Future<void> loadRuntimeConfig() async {
    try {
      final exeDir = File(Platform.resolvedExecutable).parent;
      final bundledFile = File('${exeDir.path}${Platform.pathSeparator}server_config.json');
      if (await bundledFile.exists()) {
        final raw = jsonDecode(await bundledFile.readAsString());
        if (raw is Map && raw['apiBaseUrl'] is String) {
          final bundledUrl = _normalizeUrl(raw['apiBaseUrl'].toString());
          if (bundledUrl.isNotEmpty) {
            _apiBaseUrl = bundledUrl;
          }
        }
      }
    } catch (_) {}

    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_kServerUrlPrefKey);
      if (saved != null && saved.trim().isNotEmpty) {
        _apiBaseUrl = _normalizeUrl(saved);
      }
    } catch (_) {}
  }

  static Future<void> setServerBaseUrl(String rawUrl) async {
    final normalized = _normalizeUrl(rawUrl);
    if (normalized.isEmpty) {
      throw const FormatException('Informe um endereço HTTP ou HTTPS válido para o servidor.');
    }
    _apiBaseUrl = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServerUrlPrefKey, normalized);
  }

  static bool get isSecureOrLoopback {
    final uri = Uri.tryParse(_apiBaseUrl);
    if (uri == null) return false;
    if (uri.scheme == 'https') return true;
    final h = uri.host.toLowerCase();
    return h == 'localhost' || h == '127.0.0.1' || h == '::1';
  }

  static String _normalizeUrl(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return '';
    if (!s.contains('://')) {
      s = 'http://$s';
    }
    final uri = Uri.tryParse(s);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return '';
    }
    final portPart = uri.hasPort ? ':${uri.port}' : '';
    return '${uri.scheme}://${uri.host}$portPart';
  }

  static String resolveMediaUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.isEmpty) return '';
    if (rawUrl.startsWith('http://') || rawUrl.startsWith('https://')) {
      return rawUrl;
    }
    final normalizedPath = rawUrl.startsWith('/') ? rawUrl : '/$rawUrl';
    return '$_apiBaseUrl$normalizedPath';
  }
}
