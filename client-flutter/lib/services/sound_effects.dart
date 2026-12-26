import 'dart:ffi' as ffi;
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

enum VoxSound {
  join,
  leave,
  mute,
  unmute,
  deafen,
  pttDown,
  pttUp,
  message,
  error,
}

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

class _ToneNote {
  const _ToneNote(this.freqHz, this.durationSec, {this.volume = 0.34, this.gapAfterSec = 0.015});
  final double freqHz;
  final double durationSec;
  final double volume;
  final double gapAfterSec;
}

/// Synthesizes Discord-style UI voice chimes in memory as 16-bit 44.1kHz PCM WAV
/// and plays them asynchronously via Win32 winmm.dll on Windows (or haptic/click on mobile).
class SoundEffects {
  SoundEffects._();
  static final SoundEffects instance = SoundEffects._();

  static const int _sndAsync = 0x0001;
  static const int _sndNoDefault = 0x0002;
  static const int _sndMemory = 0x0004;

  _PlaySoundDart? _winPlaySound;
  bool _initialized = false;
  bool enabled = true;
  double volumeScale = 0.85;
  double _builtVolumeScale = 0.85;
  final Map<VoxSound, ffi.Pointer<ffi.Uint8>> _pinnedBuffers = {};

  void configure({required bool enabled, required double volume}) {
    this.enabled = enabled;
    final clamped = volume.clamp(0.0, 1.0);
    if ((clamped - _builtVolumeScale).abs() > 0.03) {
      volumeScale = clamped;
      _rebuildBuffers();
    } else {
      volumeScale = clamped;
    }
  }

  void _rebuildBuffers() {
    if (!_initialized || !Platform.isWindows || _winPlaySound == null) return;
    _builtVolumeScale = volumeScale;
    for (final s in VoxSound.values) {
      final old = _pinnedBuffers.remove(s);
      if (old != null) {
        calloc.free(old);
      }
      final wav = _buildWavFor(s);
      final ptr = calloc<ffi.Uint8>(wav.length);
      ptr.asTypedList(wav.length).setAll(0, wav);
      _pinnedBuffers[s] = ptr;
    }
  }

  void _ensureInitialized() {
    if (_initialized) return;
    _initialized = true;
    _builtVolumeScale = volumeScale;
    if (!Platform.isWindows) return;
    try {
      final winmm = ffi.DynamicLibrary.open('winmm.dll');
      _winPlaySound = winmm.lookupFunction<_PlaySoundNative, _PlaySoundDart>('PlaySoundW');
      for (final s in VoxSound.values) {
        final wav = _buildWavFor(s);
        final ptr = calloc<ffi.Uint8>(wav.length);
        ptr.asTypedList(wav.length).setAll(0, wav);
        _pinnedBuffers[s] = ptr;
      }
    } catch (_) {
      _winPlaySound = null;
    }
  }

  void play(VoxSound sound, {bool force = false}) {
    if (!enabled && !force) return;
    if (volumeScale <= 0.01 && !force) return;
    _ensureInitialized();
    if (Platform.isWindows && _winPlaySound != null) {
      final ptr = _pinnedBuffers[sound];
      if (ptr != null) {
        try {
          _winPlaySound!(ptr, 0, _sndMemory | _sndAsync | _sndNoDefault);
          return;
        } catch (_) {}
      }
    }
    // Cross-platform mobile fallback
    SystemSound.play(SystemSoundType.click);
    HapticFeedback.selectionClick();
  }

  Uint8List _buildWavFor(VoxSound sound) {
    switch (sound) {
      case VoxSound.join:
        return _synthesize([
          const _ToneNote(523.25, 0.085, volume: 0.36, gapAfterSec: 0.012), // C5
          const _ToneNote(783.99, 0.145, volume: 0.38, gapAfterSec: 0.0),   // G5
        ]);
      case VoxSound.leave:
        return _synthesize([
          const _ToneNote(659.25, 0.085, volume: 0.34, gapAfterSec: 0.012), // E5
          const _ToneNote(440.00, 0.155, volume: 0.35, gapAfterSec: 0.0),   // A4
        ]);
      case VoxSound.mute:
        return _synthesize([
          const _ToneNote(587.33, 0.055, volume: 0.28, gapAfterSec: 0.008),
          const _ToneNote(415.30, 0.075, volume: 0.28, gapAfterSec: 0.0),
        ]);
      case VoxSound.unmute:
        return _synthesize([
          const _ToneNote(440.00, 0.055, volume: 0.28, gapAfterSec: 0.008),
          const _ToneNote(659.25, 0.080, volume: 0.30, gapAfterSec: 0.0),
        ]);
      case VoxSound.deafen:
        return _synthesize([
          const _ToneNote(392.00, 0.065, volume: 0.30, gapAfterSec: 0.010),
          const _ToneNote(293.66, 0.095, volume: 0.30, gapAfterSec: 0.0),
        ]);
      case VoxSound.pttDown:
        return _synthesize([
          const _ToneNote(740.00, 0.032, volume: 0.24, gapAfterSec: 0.004),
          const _ToneNote(987.77, 0.042, volume: 0.25, gapAfterSec: 0.0),
        ]);
      case VoxSound.pttUp:
        return _synthesize([
          const _ToneNote(880.00, 0.030, volume: 0.22, gapAfterSec: 0.004),
          const _ToneNote(622.25, 0.040, volume: 0.22, gapAfterSec: 0.0),
        ]);
      case VoxSound.message:
        return _synthesize([
          const _ToneNote(587.33, 0.045, volume: 0.20, gapAfterSec: 0.008), // D5
          const _ToneNote(880.00, 0.090, volume: 0.22, gapAfterSec: 0.0),   // A5
        ]);
      case VoxSound.error:
        return _synthesize([
          const _ToneNote(277.18, 0.095, volume: 0.34, gapAfterSec: 0.025),
          const _ToneNote(220.00, 0.145, volume: 0.36, gapAfterSec: 0.0),
        ]);
    }
  }

  Uint8List _synthesize(List<_ToneNote> notes) {
    const sampleRate = 44100;
    final samples = <int>[];

    for (final note in notes) {
      final count = (note.durationSec * sampleRate).round();
      final attackSamples = math.max(1, (0.008 * sampleRate).round());

      for (var i = 0; i < count; i++) {
        final t = i / sampleRate;
        final attack = i < attackSamples ? (i / attackSamples) : 1.0;
        final decay = math.exp(-3.2 * (i / count));
        final env = attack * decay;

        // Fundamental + gentle 2nd harmonic for warm Discord-like timbre
        final wave = math.sin(2 * math.pi * note.freqHz * t) * 0.82 +
            math.sin(2 * math.pi * (note.freqHz * 2.0) * t) * 0.18;

        final pcm =
            (wave * env * note.volume * volumeScale * 32767).round().clamp(-32768, 32767);
        samples.add(pcm);
      }

      final gapCount = (note.gapAfterSec * sampleRate).round();
      for (var g = 0; g < gapCount; g++) {
        samples.add(0);
      }
    }

    final dataBytes = samples.length * 2;
    final buffer = ByteData(44 + dataBytes);

    // RIFF header
    void writeAscii(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        buffer.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    buffer.setUint32(4, 36 + dataBytes, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little); // PCM chunk size
    buffer.setUint16(20, 1, Endian.little); // PCM format = 1
    buffer.setUint16(22, 1, Endian.little); // Mono
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 2, Endian.little); // Byte rate
    buffer.setUint16(32, 2, Endian.little); // Block align
    buffer.setUint16(34, 16, Endian.little); // Bits per sample
    writeAscii(36, 'data');
    buffer.setUint32(40, dataBytes, Endian.little);

    for (var i = 0; i < samples.length; i++) {
      buffer.setInt16(44 + i * 2, samples[i], Endian.little);
    }

    return buffer.buffer.asUint8List();
  }
}
