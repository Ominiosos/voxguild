import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

typedef _PlaySoundNative = ffi.Int32 Function(
  ffi.Pointer<ffi.Uint8> pszSound,
  ffi.IntPtr hmod,
  ffi.Uint32 fdwSound,
);
typedef _PlaySoundDart = int Function(
  ffi.Pointer<ffi.Uint8> pszSound,
  int hmod,
  int fdwSound,
);

typedef _MciSendStringWNative = ffi.Uint32 Function(
  ffi.Pointer<Utf16> lpszCommand,
  ffi.Pointer<Utf16> lpszReturnString,
  ffi.Uint32 cchReturn,
  ffi.IntPtr hwndCallback,
);
typedef _MciSendStringWDart = int Function(
  ffi.Pointer<Utf16> lpszCommand,
  ffi.Pointer<Utf16> lpszReturnString,
  int cchReturn,
  int hwndCallback,
);

class SoundboardClip {
  const SoundboardClip({
    required this.id,
    required this.emoji,
    required this.label,
    this.presetId,
    this.ext,
    this.audioBase64,
  });

  final String id;
  final String emoji;
  final String label;
  final String? presetId;
  final String? ext;
  final String? audioBase64;

  bool get isPreset => presetId != null && presetId!.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'emoji': emoji,
        'label': label,
        if (presetId != null) 'presetId': presetId,
        if (ext != null) 'ext': ext,
        if (audioBase64 != null) 'audioBase64': audioBase64,
      };

  factory SoundboardClip.fromJson(Map<String, dynamic> j) => SoundboardClip(
        id: (j['id'] ?? '').toString(),
        emoji: (j['emoji'] ?? '🔊').toString(),
        label: (j['label'] ?? 'Efeito').toString(),
        presetId: j['presetId']?.toString(),
        ext: j['ext']?.toString(),
        audioBase64: j['audioBase64']?.toString(),
      );
}

class ActiveSoundboardEvent {
  const ActiveSoundboardEvent({
    required this.userId,
    required this.displayName,
    required this.emoji,
    required this.label,
    required this.timestampMs,
  });

  final String userId;
  final String displayName;
  final String emoji;
  final String label;
  final int timestampMs;
}

/// Built-in + Custom Audio Soundboard Engine ("Efeitos Sonoros estilo Ratinho")
/// with zero-dependency multi-oscillator 44.1kHz WAV synthesis AND native Win32
/// `.mp3` / `.wav` / `.m4a` playback via `winmm.dll` (`PlaySound` + `mciSendStringW`).
class SoundboardService {
  SoundboardService._();
  static final SoundboardService instance = SoundboardService._();

  static const String _kCustomClipsPrefKey = 'vox_soundboard_custom_clips_v1';
  static const int maxCustomClipBytes = 460 * 1024; // ~460 KB

  static const List<SoundboardClip> builtInPresets = [
    SoundboardClip(
      id: 'preset_ratinho',
      emoji: '🐭',
      label: 'Rapaz! (Ratinho)',
      presetId: 'ratinho',
    ),
    SoundboardClip(
      id: 'preset_cavalo',
      emoji: '🐴',
      label: 'Cavalo!',
      presetId: 'cavalo',
    ),
    SoundboardClip(
      id: 'preset_airhorn',
      emoji: '📯',
      label: 'Buzina Airhorn',
      presetId: 'airhorn',
    ),
    SoundboardClip(
      id: 'preset_rimshot',
      emoji: '🥁',
      label: 'Ba Dum Tss!',
      presetId: 'rimshot',
    ),
    SoundboardClip(
      id: 'preset_boom',
      emoji: '💀',
      label: 'Vine Boom',
      presetId: 'boom',
    ),
    SoundboardClip(
      id: 'preset_trombone',
      emoji: '🎺',
      label: 'Wah-Wah Fail',
      presetId: 'trombone',
    ),
  ];

  static const int _sndAsync = 0x0001;
  static const int _sndNoDefault = 0x0002;
  static const int _sndMemory = 0x0004;

  _PlaySoundDart? _winPlaySound;
  _MciSendStringWDart? _mciSendString;
  bool _ffiLoaded = false;
  ffi.Pointer<ffi.Uint8>? _activeWavPtr;
  final Map<String, Uint8List> _presetWavCache = {};

  List<SoundboardClip> customClips = [];
  bool loaded = false;

  Future<void> ensureLoaded() async {
    if (loaded) return;
    loaded = true;
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_kCustomClipsPrefKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw);
        if (list is List) {
          customClips = list
              .whereType<Map>()
              .map((m) => SoundboardClip.fromJson(m.map((k, v) => MapEntry(k.toString(), v))))
              .toList();
        }
      }
    } catch (_) {}
  }

  Future<void> _persistCustomClips() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        _kCustomClipsPrefKey,
        jsonEncode(customClips.map((c) => c.toJson()).toList()),
      );
    } catch (_) {}
  }

  /// Opens native OS file picker for `.mp3`, `.wav`, `.m4a`, or `.wma` audio files.
  Future<({Uint8List bytes, String filename, String ext})?> pickCustomAudioFile() async {
    if (Platform.isWindows) {
      final res = await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-Sta',
          '-WindowStyle',
          'Hidden',
          '-Command',
          "[Console]::OutputEncoding = [System.Text.Encoding]::UTF8; "
              "Add-Type -AssemblyName System.Windows.Forms; "
              "\$d = New-Object System.Windows.Forms.OpenFileDialog; "
              "\$d.Title = 'Escolher efeito de áudio (.mp3, .wav, .m4a)'; "
              "\$d.Filter = 'Áudios (*.mp3;*.wav;*.m4a;*.wma)|*.mp3;*.wav;*.m4a;*.wma'; "
              "if (\$d.ShowDialog() -eq 'OK') { Write-Output \$d.FileName }",
        ],
      );
      final chosenPath = res.stdout.toString().trim();
      if (chosenPath.isEmpty) return null;
      final file = File(chosenPath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final name = p.basename(chosenPath);
      final ext = p.extension(chosenPath).toLowerCase().replaceAll('.', '');
      return (bytes: bytes, filename: name, ext: ext.isEmpty ? 'mp3' : ext);
    }

    // Mobile fallback
    final xfile = await ImagePicker().pickMedia();
    if (xfile == null) return null;
    final bytes = await xfile.readAsBytes();
    final ext = p.extension(xfile.name).toLowerCase().replaceAll('.', '');
    return (bytes: bytes, filename: xfile.name, ext: ext.isEmpty ? 'mp3' : ext);
  }

  Future<SoundboardClip> addCustomClip({
    required String label,
    required String emoji,
    required Uint8List bytes,
    required String ext,
  }) async {
    await ensureLoaded();
    if (bytes.isEmpty) {
      throw Exception('O arquivo de áudio selecionado está vazio.');
    }
    if (bytes.length > maxCustomClipBytes) {
      final kb = (bytes.length / 1024).round();
      throw Exception(
        'Esse áudio tem $kb KB. Escolha um efeito curto de até 460 KB (ex.: ~5 a 10s em MP3).',
      );
    }
    final cleanExt = ext.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final clip = SoundboardClip(
      id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
      emoji: emoji.trim().isEmpty ? '🔊' : emoji.trim(),
      label: label.trim().isEmpty ? 'Meu Efeito' : label.trim(),
      ext: cleanExt.isEmpty ? 'mp3' : cleanExt,
      audioBase64: base64Encode(bytes),
    );
    customClips = [clip, ...customClips].take(16).toList();
    await _persistCustomClips();
    return clip;
  }

  Future<void> removeCustomClip(String id) async {
    await ensureLoaded();
    customClips = customClips.where((c) => c.id != id).toList();
    await _persistCustomClips();
  }

  void _initWin32Ffi() {
    if (_ffiLoaded) return;
    _ffiLoaded = true;
    if (!Platform.isWindows) return;
    try {
      final winmm = ffi.DynamicLibrary.open('winmm.dll');
      _winPlaySound = winmm.lookupFunction<_PlaySoundNative, _PlaySoundDart>('PlaySound');
      _mciSendString =
          winmm.lookupFunction<_MciSendStringWNative, _MciSendStringWDart>('mciSendStringW');
    } catch (_) {}
  }

  Future<void> playClip({
    String? presetId,
    String? audioBase64,
    String? ext,
    double volume = 0.88,
  }) async {
    if (!Platform.isWindows) {
      HapticFeedback.mediumImpact();
      SystemSound.play(SystemSoundType.alert);
      return;
    }

    _initWin32Ffi();

    if (presetId != null && presetId.isNotEmpty) {
      final wav = _presetWavCache.putIfAbsent(
        presetId,
        () => _synthesizePresetWav(presetId, volume.clamp(0.15, 1.0)),
      );
      _playWavInMemory(wav);
      return;
    }

    if (audioBase64 != null && audioBase64.isNotEmpty) {
      try {
        final bytes = base64Decode(audioBase64);
        final cleanExt = (ext ?? 'mp3').toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        if (cleanExt == 'wav' &&
            bytes.length > 44 &&
            bytes[0] == 0x52 &&
            bytes[1] == 0x49 &&
            bytes[2] == 0x46 &&
            bytes[3] == 0x46) {
          _playWavInMemory(bytes);
          return;
        }
        await _playAudioFileViaMci(bytes, cleanExt.isEmpty ? 'mp3' : cleanExt);
      } catch (_) {}
    }
  }

  void _playWavInMemory(Uint8List wavBytes) {
    if (_winPlaySound == null) return;
    try {
      _winPlaySound!(ffi.nullptr, 0, 0);
      if (_activeWavPtr != null) {
        calloc.free(_activeWavPtr!);
        _activeWavPtr = null;
      }
      final ptr = calloc<ffi.Uint8>(wavBytes.length);
      ptr.asTypedList(wavBytes.length).setAll(0, wavBytes);
      _activeWavPtr = ptr;
      _winPlaySound!(ptr, 0, _sndMemory | _sndAsync | _sndNoDefault);
    } catch (_) {}
  }

  Future<void> _playAudioFileViaMci(Uint8List bytes, String ext) async {
    final mci = _mciSendString;
    if (mci == null) return;
    try {
      final tmpFile = File('${Directory.systemTemp.path}\\voxguild_sb_active.$ext');
      _runMci('close voxsb');
      await tmpFile.writeAsBytes(bytes, flush: true);
      final escapedPath = tmpFile.path.replaceAll('"', '');
      _runMci('open "$escapedPath" type mpegvideo alias voxsb');
      _runMci('play voxsb from 0');
    } catch (_) {}
  }

  void _runMci(String command) {
    final mci = _mciSendString;
    if (mci == null) return;
    final cmdPtr = command.toNativeUtf16();
    try {
      mci(cmdPtr, ffi.nullptr, 0, 0);
    } finally {
      calloc.free(cmdPtr);
    }
  }

  static Uint8List _synthesizePresetWav(String presetId, double vol) {
    const sr = 44100;
    final samples = <double>[];
    final rng = math.Random(42);

    void addSegment({
      required double durSec,
      required double Function(double t, double progress) gen,
      double gapSec = 0.0,
    }) {
      final n = (durSec * sr).round();
      for (var i = 0; i < n; i++) {
        samples.add(gen(i / sr, i / n));
      }
      final g = (gapSec * sr).round();
      for (var i = 0; i < g; i++) {
        samples.add(0.0);
      }
    }

    double brassWave(double freq, double t) {
      return math.sin(2 * math.pi * freq * t) * 0.55 +
          math.sin(2 * math.pi * freq * 2 * t) * 0.28 +
          math.sin(2 * math.pi * freq * 3 * t) * 0.14 +
          math.sin(2 * math.pi * freq * 4 * t) * 0.06;
    }

    switch (presetId) {
      case 'ratinho':
        // Classic Brazilian TV auditorium whistle swoop + punchy brass double-hit!
        addSegment(
          durSec: 0.24,
          gapSec: 0.025,
          gen: (t, p) {
            final freq = 620.0 + 1150.0 * math.sin(p * math.pi * 0.85);
            final vibrato = math.sin(2 * math.pi * 26 * t) * 28.0;
            final env = (p < 0.08 ? p / 0.08 : 1.0) * (1.0 - p * 0.25);
            return math.sin(2 * math.pi * (freq + vibrato) * t) * env * 0.68;
          },
        );
        addSegment(
          durSec: 0.11,
          gapSec: 0.035,
          gen: (t, p) {
            final env = math.exp(-5.5 * p);
            return (brassWave(523.25, t) + (rng.nextDouble() - 0.5) * 0.18 * math.exp(-18 * p)) *
                env *
                0.85;
          },
        );
        addSegment(
          durSec: 0.28,
          gen: (t, p) {
            final env = (p < 0.05 ? p / 0.05 : 1.0) * math.exp(-3.2 * p);
            return (brassWave(659.25, t) * 0.6 + brassWave(783.99, t) * 0.4) * env * 0.90;
          },
        );
        break;

      case 'cavalo':
        // Dramatic gallop rhythm + bold low-brass chord hit!
        for (final f in [329.63, 392.00, 523.25]) {
          addSegment(
            durSec: f == 523.25 ? 0.34 : 0.09,
            gapSec: 0.025,
            gen: (t, p) {
              final env = (p < 0.06 ? p / 0.06 : 1.0) * math.exp(-2.8 * p);
              return (brassWave(f, t) * 0.7 + brassWave(f * 0.5, t) * 0.3) * env * 0.88;
            },
          );
        }
        break;

      case 'airhorn':
        // Triple stadium airhorn blast (detuned saw/brass stack)!
        for (final dur in [0.12, 0.12, 0.42]) {
          addSegment(
            durSec: dur,
            gapSec: 0.035,
            gen: (t, p) {
              final env = (p < 0.05 ? p / 0.05 : 1.0) * (p > 0.82 ? (1.0 - p) / 0.18 : 1.0);
              final horn = brassWave(466.16, t) * 0.5 +
                  brassWave(471.0, t) * 0.35 +
                  brassWave(932.33, t) * 0.22;
              return horn.clamp(-1.0, 1.0) * env * 0.82;
            },
          );
        }
        break;

      case 'rimshot':
        // Ba - Dum - Tssss!
        addSegment(
          durSec: 0.11,
          gapSec: 0.05,
          gen: (t, p) {
            final freq = 185.0 * math.exp(-3.5 * p) + 70.0;
            final snare = (rng.nextDouble() * 2 - 1) * math.exp(-12 * p) * 0.45;
            return (math.sin(2 * math.pi * freq * t) * math.exp(-7 * p) * 0.75 + snare);
          },
        );
        addSegment(
          durSec: 0.14,
          gapSec: 0.04,
          gen: (t, p) {
            final freq = 130.0 * math.exp(-3.0 * p) + 55.0;
            return math.sin(2 * math.pi * freq * t) * math.exp(-5.5 * p) * 0.88;
          },
        );
        addSegment(
          durSec: 0.52,
          gen: (t, p) {
            final shimmer = (rng.nextDouble() * 2 - 1) *
                (0.65 + 0.35 * math.sin(2 * math.pi * 3200 * t)) *
                math.exp(-4.2 * p);
            return shimmer * 0.65;
          },
        );
        break;

      case 'boom':
        // Vine sub-bass cinematic impact boom!
        addSegment(
          durSec: 0.62,
          gen: (t, p) {
            final freq = 135.0 * math.exp(-6.5 * p) + 36.0;
            final punch = (rng.nextDouble() * 2 - 1) * math.exp(-35 * p) * 0.35;
            final sub = math.sin(2 * math.pi * freq * t) * math.exp(-2.6 * p);
            return (sub * 0.95 + punch).clamp(-1.0, 1.0);
          },
        );
        break;

      case 'trombone':
      default:
        // Sad trombone: Wah - Wah - Wah - Waaaaah
        for (final step in [
          (f0: 311.13, f1: 298.0, d: 0.22),
          (f0: 293.66, f1: 280.0, d: 0.22),
          (f0: 277.18, f1: 264.0, d: 0.22),
          (f0: 261.63, f1: 205.0, d: 0.56),
        ]) {
          addSegment(
            durSec: step.d,
            gapSec: 0.03,
            gen: (t, p) {
              final f = step.f0 + (step.f1 - step.f0) * p + math.sin(2 * math.pi * 7 * t) * 3.0;
              final env = (p < 0.08 ? p / 0.08 : 1.0) * math.exp(-1.6 * p);
              return brassWave(f, t) * env * 0.78;
            },
          );
        }
        break;
    }

    final dataBytes = samples.length * 2;
    final buf = ByteData(44 + dataBytes);
    void ascii(int off, String s) {
      for (var i = 0; i < s.length; i++) {
        buf.setUint8(off + i, s.codeUnitAt(i));
      }
    }

    ascii(0, 'RIFF');
    buf.setUint32(4, 36 + dataBytes, Endian.little);
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    buf.setUint32(16, 16, Endian.little);
    buf.setUint16(20, 1, Endian.little);
    buf.setUint16(22, 1, Endian.little);
    buf.setUint32(24, sr, Endian.little);
    buf.setUint32(28, sr * 2, Endian.little);
    buf.setUint16(32, 2, Endian.little);
    buf.setUint16(34, 16, Endian.little);
    ascii(36, 'data');
    buf.setUint32(40, dataBytes, Endian.little);

    for (var i = 0; i < samples.length; i++) {
      final pcm = (samples[i] * vol * 32767).round().clamp(-32768, 32767);
      buf.setInt16(44 + i * 2, pcm, Endian.little);
    }
    return buf.buffer.asUint8List();
  }
}
