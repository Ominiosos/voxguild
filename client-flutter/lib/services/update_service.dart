import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import '../core/config.dart';

class ReleaseManifest {
  const ReleaseManifest({
    required this.version,
    required this.buildNumber,
    required this.downloadUrl,
    required this.releaseNotes,
    this.sha256 = '',
    this.sizeBytes = 0,
    this.available = false,
  });

  final String version;
  final int buildNumber;
  final String downloadUrl;
  final String releaseNotes;
  final String sha256;
  final int sizeBytes;
  final bool available;

  static final RegExp _strictSemverRe = RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+$');
  static final RegExp _sha256HexRe = RegExp(r'^[a-fA-F0-9]{64}$');

  bool get hasValidVersion => _strictSemverRe.hasMatch(version);
  bool get hasValidSha256 => _sha256HexRe.hasMatch(sha256);

  bool get isNewerThanCurrent {
    if (!available || downloadUrl.isEmpty || !hasValidVersion) return false;
    if (buildNumber > VoxConfig.appBuildNumber) return true;
    return _compareSemver(version, VoxConfig.appVersion) > 0;
  }

  static int _compareSemver(String a, String b) {
    final pa = a.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final pb = b.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (var i = 0; i < 3; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  factory ReleaseManifest.fromJson(Map<String, dynamic> j) => ReleaseManifest(
        version: (j['version'] ?? '0.0.0').toString().trim(),
        buildNumber: (j['buildNumber'] is num) ? (j['buildNumber'] as num).toInt() : 0,
        downloadUrl: (j['downloadUrl'] ?? '').toString().trim(),
        releaseNotes: (j['releaseNotes'] ?? 'Melhorias de segurança, desempenho e voz.').toString(),
        sha256: (j['sha256'] ?? '').toString().trim().toLowerCase(),
        sizeBytes: (j['sizeBytes'] is num) ? (j['sizeBytes'] as num).toInt() : 0,
        available: j['available'] == true,
      );
}

class UpdateService {
  static Future<ReleaseManifest?> checkLatest() async {
    try {
      final uri = Uri.parse('${VoxConfig.apiBaseUrl}/api/releases/latest');
      final resp = await http.get(uri).timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200 && resp.body.isNotEmpty) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic>) {
          return ReleaseManifest.fromJson(decoded);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Downloads the Windows release .zip with live progress, verifies cryptographic SHA-256
  /// integrity before touching disk extraction, stages via safe environment variables, and restarts.
  static Future<void> downloadAndInstallWindowsUpdate({
    required ReleaseManifest manifest,
    required void Function(double progress, String status) onProgress,
  }) async {
    if (!Platform.isWindows) {
      throw Exception(
        'No celular Android, abra https://voxguild-ominiosos.netlify.app no navegador para instalar o novo APK.',
      );
    }
    if (!manifest.hasValidVersion) {
      throw Exception('Versão do manifesto inválida ou insegura.');
    }
    if (!manifest.hasValidSha256) {
      throw Exception(
        'Atualização bloqueada: o pacote no servidor não possui assinatura SHA-256 válida.',
      );
    }

    final parsedUrl = Uri.tryParse(manifest.downloadUrl);
    if (parsedUrl == null || (parsedUrl.scheme != 'http' && parsedUrl.scheme != 'https')) {
      throw Exception('URL de atualização inválida.');
    }

    onProgress(0.02, 'Conectando ao servidor de atualização...');
    final client = http.Client();
    try {
      final req = http.Request('GET', parsedUrl);
      final streamed = await client.send(req);
      if (streamed.statusCode != 200) {
        throw Exception('Falha HTTP ${streamed.statusCode} ao baixar atualização.');
      }

      final total = streamed.contentLength ?? manifest.sizeBytes;
      final tempDir = Directory.systemTemp;
      final zipFile = File('${tempDir.path}\\voxguild_update_${manifest.version}.zip');
      if (await zipFile.exists()) {
        await zipFile.delete();
      }

      final sink = zipFile.openWrite();
      int received = 0;
      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          final pct = (received / total).clamp(0.0, 0.82);
          final mb = (received / 1048576).toStringAsFixed(1);
          final totalMb = (total / 1048576).toStringAsFixed(1);
          onProgress(pct, 'Baixando v${manifest.version}... ($mb / $totalMb MB)');
        } else {
          final mb = (received / 1048576).toStringAsFixed(1);
          onProgress(0.5, 'Baixando v${manifest.version}... ($mb MB)');
        }
      }
      await sink.close();

      onProgress(0.86, 'Verificando integridade criptográfica SHA-256...');
      final zipBytes = await zipFile.readAsBytes();
      final actualSha256 = sha256.convert(zipBytes).toString().toLowerCase();
      if (actualSha256 != manifest.sha256.toLowerCase()) {
        try {
          await zipFile.delete();
        } catch (_) {}
        throw Exception(
          'Falha de integridade SHA-256! O arquivo foi corrompido ou adulterado e foi bloqueado por segurança.',
        );
      }

      onProgress(0.91, 'Extraindo pacote verificado...');
      final stageDir = Directory('${tempDir.path}\\voxguild_staged_${manifest.version}');
      if (await stageDir.exists()) {
        await stageDir.delete(recursive: true);
      }
      await stageDir.create(recursive: true);

      // Pass paths strictly via environment variables (zero shell/quote injection surface)
      final extractRes = await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          r'Expand-Archive -LiteralPath $env:VOX_ZIP_PATH -DestinationPath $env:VOX_STAGE_DIR -Force',
        ],
        environment: {
          'VOX_ZIP_PATH': zipFile.path,
          'VOX_STAGE_DIR': stageDir.path,
        },
      );
      if (extractRes.exitCode != 0) {
        throw Exception('Falha ao extrair atualização: ${extractRes.stderr}');
      }

      onProgress(0.98, 'Aplicando atualização e reiniciando...');
      final installDir = File(Platform.resolvedExecutable).parent.path;
      final exeName = File(Platform.resolvedExecutable).uri.pathSegments.last;
      final currentPid = pid.toString();

      final updaterScript = File('${tempDir.path}\\apply_voxguild_update.ps1');
      await updaterScript.writeAsString(r'''
$ErrorActionPreference = "SilentlyContinue"
Wait-Process -Id ([int]$env:VOX_WAIT_PID) -Timeout 12
Start-Sleep -Milliseconds 600
$source = $env:VOX_STAGE_DIR
if (Test-Path "$source\VoxGuild") { $source = "$source\VoxGuild" }
Copy-Item -Path "$source\*" -Destination $env:VOX_INSTALL_DIR -Recurse -Force
$exeFull = Join-Path $env:VOX_INSTALL_DIR $env:VOX_EXE_NAME
Start-Process -FilePath $exeFull -WorkingDirectory $env:VOX_INSTALL_DIR
''');

      await Process.start(
        'powershell.exe',
        [
          '-NoProfile',
          '-WindowStyle',
          'Hidden',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          updaterScript.path,
        ],
        environment: {
          'VOX_WAIT_PID': currentPid,
          'VOX_STAGE_DIR': stageDir.path,
          'VOX_INSTALL_DIR': installDir,
          'VOX_EXE_NAME': exeName,
        },
        mode: ProcessStartMode.detached,
      );

      exit(0);
    } finally {
      client.close();
    }
  }
}
