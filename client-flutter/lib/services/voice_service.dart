import 'dart:async';
import 'dart:convert';
import 'dart:io'
    show
        ConnectionTask,
        Datagram,
        HttpClient,
        InternetAddress,
        InternetAddressType,
        NetworkInterface,
        RawDatagramSocket,
        RawSocketEvent,
        SecureSocket,
        Socket,
        SocketOption,
        WebSocket;
import 'dart:typed_data';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../core/security.dart';
import '../models/models.dart';

class _DirectP2PLink {
  _DirectP2PLink({required this.peerId, required this.pc});

  final String peerId;
  final RTCPeerConnection pc;
  MediaStream? remoteStream;
  RTCVideoRenderer? renderer;
  bool connected = false;
  bool remoteDescSet = false;
  final List<RTCIceCandidate> pendingCandidates = [];
  int? rttMs;

  bool get isDeliveringAudio => connected && remoteStream != null;

  Future<void> dispose() async {
    connected = false;
    try {
      renderer?.srcObject = null;
      await renderer?.dispose();
    } catch (_) {}
    renderer = null;
    remoteStream = null;
    pendingCandidates.clear();
    try {
      await pc.close();
    } catch (_) {}
  }
}

class _LocalUdpBridge {
  _LocalUdpBridge({
    required this.hostIp,
    required this.libwebrtcPort,
    required this.socket,
    required this.sub,
    required this.score,
    required this.priority,
  });

  final String hostIp;
  int libwebrtcPort;
  final RawDatagramSocket socket;
  final StreamSubscription<RawSocketEvent> sub;
  final int score;
  final int priority;
  bool candidateInjected = false;

  void sendToLibwebrtc(Uint8List data) {
    try {
      socket.send(data, InternetAddress(hostIp), libwebrtcPort);
    } catch (_) {}
  }

  Future<void> close() async {
    try {
      await sub.cancel();
    } catch (_) {}
    try {
      socket.close();
    } catch (_) {}
  }
}

enum VoiceConnectionState {
  disconnected,
  connecting,
  connected,
  warning,
  error,
}

class VoiceDiagnostics {
  const VoiceDiagnostics({
    required this.state,
    required this.headline,
    this.details,
    this.pingMs,
  });

  final VoiceConnectionState state;
  final String headline;
  final String? details;
  final int? pingMs;
}

class AudioPreferences {
  AudioPreferences({
    this.inputDeviceId,
    this.outputDeviceId,
    this.videoDeviceId,
    this.outputVolume = 1.0,
    this.vadThreshold = 5,
    this.echoCancellation = true,
    this.noiseSuppression = true,
    this.autoGainControl = true,
  });

  String? inputDeviceId;
  String? outputDeviceId;
  String? videoDeviceId;
  double outputVolume;
  int vadThreshold;
  bool echoCancellation;
  bool noiseSuppression;
  bool autoGainControl;
}

/// Full WebRTC Audio + Camera Video + Screen Sharing SFU client
/// powered by Go pion/webrtc/v4.
class VoiceService {
  static const _kPrefInputId = 'vox_audio_input_id';
  static const _kPrefOutputId = 'vox_audio_output_id';
  static const _kPrefVideoId = 'vox_video_input_id';
  static const _kPrefOutVol = 'vox_audio_out_vol';
  static const _kPrefVad = 'vox_audio_vad';
  static const _kPrefEcho = 'vox_audio_echo';
  static const _kPrefNoise = 'vox_audio_noise';
  static const _kPrefAgc = 'vox_audio_agc';
  static const _kPrefPeerVols = 'vox_audio_peer_volumes';

  final Map<String, double> _peerVolumes = <String, double>{};

  double peerVolumeFor(String userId) => (_peerVolumes[userId] ?? 1.0).clamp(0.0, 2.0);

  Future<void> setPeerVolume(String userId, double multiplier) async {
    if (userId.isEmpty) return;
    final clamped = multiplier.clamp(0.0, 2.0);
    if ((clamped - 1.0).abs() < 0.01) {
      _peerVolumes.remove(userId);
    } else {
      _peerVolumes[userId] = clamped;
    }
    _applyRemoteVolume();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_kPrefPeerVols, jsonEncode(_peerVolumes));
    } catch (_) {}
  }

  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  MediaStream? _cameraStream;
  MediaStream? _screenStream;
  RTCRtpSender? _cameraSender;
  RTCRtpSender? _screenSender;

  RTCVideoRenderer? localCameraRenderer;
  RTCVideoRenderer? localScreenRenderer;
  final Map<String, RTCVideoRenderer> remoteCameraRenderers = {};
  final Map<String, RTCVideoRenderer> remoteScreenRenderers = {};

  WebSocketChannel? _ws;
  StreamSubscription<dynamic>? _wsSub;
  Timer? _pingTimer;
  Timer? _meterTimer;
  int? _lastPingSentMs;
  int? lastRttMs;
  final List<int> _recentRtts = [];
  final Map<String, MediaStream> _remoteAudioStreams = {};
  final Map<String, RTCVideoRenderer> _audioRenderers = {};

  // Hybrid Direct P2P Fast-Path (Brazil <-> Brazil direct UDP ~12-25ms with 0-drop SFU fallback)
  String _selfUserId = '';
  List<Map<String, dynamic>> _activeIceServers = const [];
  final Map<String, _DirectP2PLink> _p2pLinks = {};
  final List<VoiceParticipant> _knownParticipants = [];
  Completer<void>? _localMicReadyCompleter;
  Timer? _p2pWatchdogTimer;

  // Local UDP <-> Binary WebSocket bridge so WebRTC DTLS-SRTP media traverses
  // cloud HTTPS/WSS reverse proxies (Render Free port 443) and symmetric CGNATs.
  final Map<String, _LocalUdpBridge> _udpBridges = {};
  final Map<String, _LocalUdpBridge> _stunTxRoutes = {};
  final List<Uint8List> _pendingInboundTunnelPkts = [];
  _LocalUdpBridge? _preferredBridge;
  _LocalUdpBridge? _nominatedBridge;
  bool _remoteDescriptionSet = false;
  Completer<void>? _mediaConnectedCompleter;

  final AudioPreferences prefs = AudioPreferences();

  bool muted = false;
  bool deafened = false;
  bool pttMode = false;
  bool pttPressed = false;
  bool loopback = false;
  bool cameraOn = false;
  bool screenSharing = false;
  bool micAvailable = true;
  int liveMicLevel = 0;
  bool _vadSpeaking = false;

  VoiceConnectionState state = VoiceConnectionState.disconnected;
  String? activeChannelId;
  int _joinGeneration = 0;

  final void Function(List<VoiceParticipant> participants)? onParticipantsUpdated;
  final void Function(VoiceDiagnostics diagnostics)? onDiagnosticsChanged;
  final void Function(int level, bool speaking)? onLocalAudioActivity;
  final void Function()? onVideoStreamsChanged;
  final void Function(String type, Map<String, dynamic> payload)? onNettestEvent;
  final void Function(Map<String, dynamic> payload)? onSoundboardPlayed;

  VoiceService({
    this.onParticipantsUpdated,
    this.onDiagnosticsChanged,
    this.onLocalAudioActivity,
    this.onVideoStreamsChanged,
    this.onNettestEvent,
    this.onSoundboardPlayed,
  });

  bool get connected =>
      state == VoiceConnectionState.connected || state == VoiceConnectionState.warning;

  bool get _activeOrConnecting =>
      connected || state == VoiceConnectionState.connecting;

  bool get isMicGateOpen {
    if (!_activeOrConnecting || !micAvailable || muted || deafened) return false;
    if (pttMode) return pttPressed;
    return true;
  }

  bool get isActivelySpeaking {
    if (!isMicGateOpen) return false;
    if (pttMode) return pttPressed;
    return _vadSpeaking;
  }

  bool get hasActiveP2PFastPath => _p2pLinks.values.any((l) => l.isDeliveringAudio);

  int? get bestRttMs {
    int? bestP2p;
    for (final l in _p2pLinks.values) {
      if (l.isDeliveringAudio && l.rttMs != null && l.rttMs! > 0) {
        if (bestP2p == null || l.rttMs! < bestP2p) {
          bestP2p = l.rttMs!;
        }
      }
    }
    if (bestP2p != null) return bestP2p;
    if (_recentRtts.isNotEmpty) {
      var minVal = _recentRtts.first;
      for (final v in _recentRtts) {
        if (v > 0 && v < minVal) minVal = v;
      }
      return minVal;
    }
    return lastRttMs;
  }

  /// Estimated one-way mouth-to-ear network voice delay (RTT / 2).
  int? get oneWayVoiceDelayMs {
    final rtt = bestRttMs;
    if (rtt == null || rtt <= 0) return null;
    return ((rtt + 1) ~/ 2).clamp(1, 999);
  }

  Future<void> loadPreferences() async {
    try {
      final sp = await SharedPreferences.getInstance();
      prefs.inputDeviceId = sp.getString(_kPrefInputId);
      prefs.outputDeviceId = sp.getString(_kPrefOutputId);
      prefs.videoDeviceId = sp.getString(_kPrefVideoId);
      prefs.outputVolume = sp.getDouble(_kPrefOutVol) ?? 1.0;
      prefs.vadThreshold = sp.getInt(_kPrefVad) ?? 5;
      prefs.echoCancellation = sp.getBool(_kPrefEcho) ?? true;
      prefs.noiseSuppression = sp.getBool(_kPrefNoise) ?? true;
      prefs.autoGainControl = sp.getBool(_kPrefAgc) ?? true;
      final rawPeerVols = sp.getString(_kPrefPeerVols);
      if (rawPeerVols != null && rawPeerVols.isNotEmpty) {
        final decoded = jsonDecode(rawPeerVols);
        if (decoded is Map) {
          _peerVolumes.clear();
          decoded.forEach((k, v) {
            if (v is num) {
              _peerVolumes[k.toString()] = v.toDouble().clamp(0.0, 2.0);
            }
          });
        }
      }
      if (prefs.outputDeviceId != null && prefs.outputDeviceId!.isNotEmpty) {
        try {
          await Helper.selectAudioOutput(prefs.outputDeviceId!);
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<({
    List<MediaDeviceInfo> inputs,
    List<MediaDeviceInfo> outputs,
    List<MediaDeviceInfo> cameras,
  })> listMediaDevices() async {
    try {
      var devices = await navigator.mediaDevices.enumerateDevices();
      final hasLabels = devices.any((d) => d.label.trim().isNotEmpty);
      if (!hasLabels) {
        try {
          final probe = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': false});
          _quietStopStream(probe);
          devices = await navigator.mediaDevices.enumerateDevices();
        } catch (_) {}
      }
      final inputs = devices.where((d) => d.kind == 'audioinput').toList();
      final outputs = devices.where((d) => d.kind == 'audiooutput').toList();
      final cameras = devices.where((d) => d.kind == 'videoinput').toList();
      return (inputs: inputs, outputs: outputs, cameras: cameras);
    } catch (_) {
      return (
        inputs: <MediaDeviceInfo>[],
        outputs: <MediaDeviceInfo>[],
        cameras: <MediaDeviceInfo>[],
      );
    }
  }

  Future<void> updateAudioPreferences({
    String? inputDeviceId,
    bool updateInput = false,
    String? outputDeviceId,
    bool updateOutput = false,
    String? videoDeviceId,
    bool updateVideo = false,
    double? outputVolume,
    int? vadThreshold,
    bool? echoCancellation,
    bool? noiseSuppression,
    bool? autoGainControl,
  }) async {
    bool needMicReopen = false;
    bool needCamReopen = false;

    if (updateInput && prefs.inputDeviceId != inputDeviceId) {
      prefs.inputDeviceId = (inputDeviceId == null || inputDeviceId.isEmpty) ? null : inputDeviceId;
      needMicReopen = true;
    }
    if (updateOutput && prefs.outputDeviceId != outputDeviceId) {
      prefs.outputDeviceId =
          (outputDeviceId == null || outputDeviceId.isEmpty) ? null : outputDeviceId;
      if (prefs.outputDeviceId != null) {
        try {
          await Helper.selectAudioOutput(prefs.outputDeviceId!);
        } catch (_) {}
      }
    }
    if (updateVideo && prefs.videoDeviceId != videoDeviceId) {
      prefs.videoDeviceId =
          (videoDeviceId == null || videoDeviceId.isEmpty) ? null : videoDeviceId;
      needCamReopen = true;
    }
    if (outputVolume != null) {
      prefs.outputVolume = outputVolume.clamp(0.0, 1.0);
      _applyRemoteVolume();
    }
    if (vadThreshold != null) {
      prefs.vadThreshold = vadThreshold.clamp(1, 50);
    }
    if (echoCancellation != null && prefs.echoCancellation != echoCancellation) {
      prefs.echoCancellation = echoCancellation;
      needMicReopen = true;
    }
    if (noiseSuppression != null && prefs.noiseSuppression != noiseSuppression) {
      prefs.noiseSuppression = noiseSuppression;
      needMicReopen = true;
    }
    if (autoGainControl != null && prefs.autoGainControl != autoGainControl) {
      prefs.autoGainControl = autoGainControl;
      needMicReopen = true;
    }

    try {
      final sp = await SharedPreferences.getInstance();
      if (prefs.inputDeviceId != null) {
        await sp.setString(_kPrefInputId, prefs.inputDeviceId!);
      } else {
        await sp.remove(_kPrefInputId);
      }
      if (prefs.outputDeviceId != null) {
        await sp.setString(_kPrefOutputId, prefs.outputDeviceId!);
      } else {
        await sp.remove(_kPrefOutputId);
      }
      if (prefs.videoDeviceId != null) {
        await sp.setString(_kPrefVideoId, prefs.videoDeviceId!);
      } else {
        await sp.remove(_kPrefVideoId);
      }
      await sp.setDouble(_kPrefOutVol, prefs.outputVolume);
      await sp.setInt(_kPrefVad, prefs.vadThreshold);
      await sp.setBool(_kPrefEcho, prefs.echoCancellation);
      await sp.setBool(_kPrefNoise, prefs.noiseSuppression);
      await sp.setBool(_kPrefAgc, prefs.autoGainControl);
    } catch (_) {}

    if (needMicReopen && connected && _pc != null) {
      await _hotSwapMicrophoneTrack();
    }
    if (needCamReopen && connected && cameraOn && _pc != null) {
      await disableCamera();
      await enableCamera();
    }
  }

  Map<String, dynamic> buildAudioConstraints({bool? overrideEchoCancellation}) {
    final inId = prefs.inputDeviceId;
    return <String, dynamic>{
      if (inId != null && inId.isNotEmpty) 'deviceId': inId,
      'echoCancellation': overrideEchoCancellation ?? prefs.echoCancellation,
      'noiseSuppression': prefs.noiseSuppression,
      'autoGainControl': prefs.autoGainControl,
      if (inId != null && inId.isNotEmpty)
        'optional': [
          {'sourceId': inId},
        ],
    };
  }

  Future<MediaStream> _openSelectedMicStream() async {
    try {
      return await navigator.mediaDevices.getUserMedia({
        'audio': buildAudioConstraints(),
        'video': false,
      });
    } catch (_) {
      if (prefs.inputDeviceId != null) {
        return navigator.mediaDevices.getUserMedia({
          'audio': {
            'echoCancellation': prefs.echoCancellation,
            'noiseSuppression': prefs.noiseSuppression,
            'autoGainControl': prefs.autoGainControl,
          },
          'video': false,
        });
      }
      rethrow;
    }
  }

  Future<void> _hotSwapMicrophoneTrack() async {
    final pc = _pc;
    if (pc == null) return;
    try {
      final newStream = await _openSelectedMicStream();
      final newTracks = newStream.getAudioTracks();
      if (newTracks.isEmpty) {
        _quietStopStream(newStream);
        return;
      }
      final newTrack = newTracks.first;
      final senders = await pc.getSenders();
      bool replaced = false;
      for (final s in senders) {
        if (s.track != null && s.track!.kind == 'audio') {
          await s.replaceTrack(newTrack);
          replaced = true;
          break;
        }
      }
      for (final link in _p2pLinks.values) {
        try {
          final p2pSenders = await link.pc.getSenders();
          for (final ps in p2pSenders) {
            if (ps.track != null && ps.track!.kind == 'audio') {
              await ps.replaceTrack(newTrack);
              break;
            }
          }
        } catch (_) {}
      }
      final oldStream = _localStream;
      _localStream = newStream;
      micAvailable = true;
      _quietStopStream(oldStream);
      _applyMicEnabled();
      if (!replaced) {
        await pc.addTrack(newTrack, newStream);
        await _sendOffer();
      }
      if (state == VoiceConnectionState.warning) {
        _emit(VoiceConnectionState.connected, 'Voz Conectada • WebRTC Opus');
      }
    } catch (_) {}
  }

  // ==============================
  // Camera & Screen Sharing
  // ==============================

  Future<void> enableCamera() async {
    final pc = _pc;
    if (!connected || pc == null || cameraOn) return;

    final camId = prefs.videoDeviceId;
    final videoConstraints = <String, dynamic>{
      'width': {'ideal': 1280},
      'height': {'ideal': 720},
      'frameRate': {'ideal': 30},
      if (camId != null && camId.isNotEmpty) 'deviceId': camId,
      if (camId != null && camId.isNotEmpty)
        'optional': [
          {'sourceId': camId},
        ],
    };

    MediaStream stream;
    try {
      stream = await navigator.mediaDevices.getUserMedia({
        'audio': false,
        'video': videoConstraints,
      });
    } catch (_) {
      if (camId != null) {
        stream = await navigator.mediaDevices.getUserMedia({
          'audio': false,
          'video': {'width': 1280, 'height': 720},
        });
      } else {
        rethrow;
      }
    }

    final vTracks = stream.getVideoTracks();
    if (vTracks.isEmpty) {
      _quietStopStream(stream);
      throw Exception('Nenhuma câmera de vídeo encontrada.');
    }

    final vTrack = vTracks.first;
    final renderer = RTCVideoRenderer();
    await renderer.initialize();
    renderer.srcObject = stream;

    _cameraStream = stream;
    localCameraRenderer = renderer;
    cameraOn = true;

    _sendSignal('video_meta', {
      'streamId': stream.id,
      'trackId': vTrack.id ?? '',
      'source': 'cam',
    });

    _cameraSender = await pc.addTrack(vTrack, stream);
    pushVoiceState();
    await _sendOffer();
    onVideoStreamsChanged?.call();
  }

  Future<void> disableCamera() async {
    if (!cameraOn && _cameraStream == null) return;
    cameraOn = false;

    final sender = _cameraSender;
    _cameraSender = null;
    final stream = _cameraStream;
    _cameraStream = null;
    final renderer = localCameraRenderer;
    localCameraRenderer = null;

    _sendSignal('video_stop', {'source': 'cam'});

    try {
      if (sender != null && _pc != null) {
        await _pc!.removeTrack(sender);
      }
    } catch (_) {}

    try {
      renderer?.srcObject = null;
      await renderer?.dispose();
    } catch (_) {}

    _quietStopStream(stream);
    pushVoiceState();
    if (connected && _pc != null) {
      try {
        await _sendOffer();
      } catch (_) {}
    }
    onVideoStreamsChanged?.call();
  }

  Future<void> startScreenShare({
    DesktopCapturerSource? desktopSource,
    int fps = 30,
    int maxHeight = 1080,
  }) async {
    final pc = _pc;
    if (!connected || pc == null) return;
    if (screenSharing) {
      await stopScreenShare();
    }

    MediaStream stream;
    if (desktopSource != null) {
      stream = await navigator.mediaDevices.getDisplayMedia({
        'video': {
          'deviceId': {'exact': desktopSource.id},
          'mandatory': {
            'frameRate': fps,
            'maxHeight': maxHeight,
          },
        },
        'audio': false,
      });
    } else {
      stream = await navigator.mediaDevices.getDisplayMedia({
        'video': true,
        'audio': false,
      });
    }

    final vTracks = stream.getVideoTracks();
    if (vTracks.isEmpty) {
      _quietStopStream(stream);
      throw Exception('Não foi possível capturar a tela selecionada.');
    }

    final vTrack = vTracks.first;
    vTrack.onEnded = () {
      stopScreenShare();
    };

    final renderer = RTCVideoRenderer();
    await renderer.initialize();
    renderer.srcObject = stream;

    _screenStream = stream;
    localScreenRenderer = renderer;
    screenSharing = true;

    _sendSignal('video_meta', {
      'streamId': stream.id,
      'trackId': vTrack.id ?? '',
      'source': 'screen',
    });

    _screenSender = await pc.addTrack(vTrack, stream);
    pushVoiceState();
    await _sendOffer();
    onVideoStreamsChanged?.call();
  }

  Future<void> stopScreenShare() async {
    if (!screenSharing && _screenStream == null) return;
    screenSharing = false;

    final sender = _screenSender;
    _screenSender = null;
    final stream = _screenStream;
    _screenStream = null;
    final renderer = localScreenRenderer;
    localScreenRenderer = null;

    _sendSignal('video_stop', {'source': 'screen'});

    try {
      if (sender != null && _pc != null) {
        await _pc!.removeTrack(sender);
      }
    } catch (_) {}

    try {
      renderer?.srcObject = null;
      await renderer?.dispose();
    } catch (_) {}

    _quietStopStream(stream);
    pushVoiceState();
    if (connected && _pc != null) {
      try {
        await _sendOffer();
      } catch (_) {}
    }
    onVideoStreamsChanged?.call();
  }

  void _emit(VoiceConnectionState nextState, String headline, {String? details}) {
    state = nextState;
    onDiagnosticsChanged?.call(VoiceDiagnostics(
      state: nextState,
      headline: headline,
      details: details,
      pingMs: oneWayVoiceDelayMs ?? lastRttMs,
    ));
  }

  Future<void> join(
    VoiceSessionInfo session, {
    bool startInPtt = false,
    bool startMuted = false,
  }) async {
    final gen = ++_joinGeneration;
    await _safeCleanup();
    if (gen != _joinGeneration) return;

    activeChannelId = session.channelId;
    pttMode = startInPtt;
    pttPressed = false;
    loopback = false;
    cameraOn = false;
    screenSharing = false;
    muted = startMuted;
    deafened = false;
    micAvailable = true;
    liveMicLevel = 0;
    _vadSpeaking = false;
    lastRttMs = null;
    _recentRtts.clear();
    _selfUserId = _extractUserIdFromVoiceJwt(session.token);

    _emit(VoiceConnectionState.connecting, 'Conectando ao servidor de voz...');

    try {
      if (prefs.outputDeviceId != null && prefs.outputDeviceId!.isNotEmpty) {
        try {
          await Helper.selectAudioOutput(prefs.outputDeviceId!);
        } catch (_) {}
      }

      final rawUri = Uri.parse(session.sfuWsUrl);
      final preferredUri = (rawUri.port == 8080)
          ? rawUri.replace(
              port: 7880,
              queryParameters: {'token': session.token},
            )
          : rawUri.replace(queryParameters: {'token': session.token});

      final isLocalHost = rawUri.host == 'localhost' ||
          rawUri.host == '127.0.0.1' ||
          rawUri.host == '::1';
      final wsConnectTimeout =
          isLocalHost ? const Duration(seconds: 6) : const Duration(seconds: 45);
      _mediaConnectedCompleter = Completer<void>();
      _localMicReadyCompleter = Completer<void>();

      WebSocketChannel ws;
      try {
        ws = await _connectLowLatencyWs(preferredUri, wsConnectTimeout);
      } catch (_) {
        if (preferredUri.port == rawUri.port) rethrow;
        final fallbackUri = rawUri.replace(queryParameters: {'token': session.token});
        ws = await _connectLowLatencyWs(fallbackUri, wsConnectTimeout);
      }

      if (gen != _joinGeneration) {
        try {
          await ws.sink.close();
        } catch (_) {}
        return;
      }

      _ws = ws;
      _wsSub = ws.stream.listen(
        _handleSfuMessage,
        onError: (Object err) {
          if (gen != _joinGeneration) return;
          _emit(
            VoiceConnectionState.error,
            'Conexão com o servidor de voz caiu',
            details: _cleanError(err),
          );
        },
        onDone: () {
          if (gen != _joinGeneration || state == VoiceConnectionState.disconnected) return;
          _emit(
            VoiceConnectionState.error,
            'Conexão encerrada pelo servidor de voz',
            details: 'O WebSocket de voz foi fechado inesperadamente.',
          );
        },
      );

      final iceServers = session.iceServers.isNotEmpty
          ? session.iceServers
          : <Map<String, dynamic>>[
              {
                'urls': [
                  'stun:stun.cloudflare.com:3478',
                  'stun:stun.l.google.com:19302',
                  'stun:stun1.l.google.com:19302',
                ],
              },
            ];
      _activeIceServers = iceServers;

      final pc = await createPeerConnection({
        'iceServers': iceServers,
        'bundlePolicy': 'max-bundle',
        'rtcpMuxPolicy': 'require',
      });
      if (gen != _joinGeneration) {
        try {
          await pc.close();
        } catch (_) {}
        return;
      }
      _pc = pc;

      pc.onIceCandidate = (RTCIceCandidate candidate) {
        final candStr = candidate.candidate;
        if (candStr == null || candStr.isEmpty) return;

        final hostUdp = _parseHostUdpCandidate(candStr);
        if (hostUdp != null) {
          if (hostUdp.isIpv4Literal) {
            unawaited(_ensureLocalUdpBridge(gen, hostUdp.address, hostUdp.port));
          } else {
            unawaited(_ensureMdnsFallbackBridges(gen, hostUdp.port));
          }
        }

        if (_isLoopbackCandidate(candStr)) {
          return;
        }

        _sendSignal('ice_candidate', {
          'candidate': candStr,
          'sdpMid': candidate.sdpMid ?? '0',
          'sdpMLineIndex': candidate.sdpMLineIndex ?? 0,
        });
      };

      pc.onIceConnectionState = (RTCIceConnectionState iceState) {
        if (gen != _joinGeneration) return;
        if (iceState == RTCIceConnectionState.RTCIceConnectionStateConnected ||
            iceState == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
          final c = _mediaConnectedCompleter;
          if (c != null && !c.isCompleted) {
            c.complete();
          }
        }
      };

      pc.onConnectionState = (RTCPeerConnectionState pcState) {
        if (gen != _joinGeneration) return;
        if (pcState == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          final c = _mediaConnectedCompleter;
          if (c != null && !c.isCompleted) {
            c.complete();
          }
          if (state == VoiceConnectionState.error) {
            _emit(VoiceConnectionState.connected, 'Voz & Vídeo Conectados • WebRTC');
          }
        } else if (pcState == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
          _emit(
            VoiceConnectionState.error,
            'Falha na rota de mídia WebRTC (ICE/UDP)',
            details:
                'Não foi possível estabelecer transporte de mídia com o servidor de voz.',
          );
        }
      };

      pc.onTrack = (RTCTrackEvent event) async {
        if (gen != _joinGeneration) return;
        MediaStream stream;
        if (event.streams.isNotEmpty) {
          stream = event.streams.first;
        } else {
          stream = await createLocalMediaStream('remote-${event.track.id}');
          await stream.addTrack(event.track);
        }

        if (event.track.kind == 'video') {
          await _attachRemoteVideoRenderer(stream, event.track);
        } else {
          _remoteAudioStreams[stream.id] = stream;
          await _attachAudioRenderer(stream);
          _applyRemoteVolume();
        }
      };

      String? micWarning;
      try {
        final stream = await _openSelectedMicStream();
        if (gen != _joinGeneration) {
          _quietStopStream(stream);
          return;
        }
        _localStream = stream;
        _applyMicEnabled();
        for (final track in stream.getAudioTracks()) {
          await pc.addTrack(track, stream);
        }
      } catch (micErr) {
        micAvailable = false;
        muted = true;
        micWarning =
            'Não foi possível acessar seu microfone. Abra "Configurar Áudio" para escolher o microfone correto. (${_cleanError(micErr)})';
      }

      if (_localMicReadyCompleter != null && !_localMicReadyCompleter!.isCompleted) {
        _localMicReadyCompleter!.complete();
      }

      _applyMicEnabled();
      await _sendOffer();
      _startPingLoop();
      _startMicMeterLoop(gen);
      _startP2PWatchdogLoop(gen);
      unawaited(_syncDirectP2PMesh(gen));

      if (micWarning != null) {
        _emit(
          VoiceConnectionState.warning,
          'Conectado (sem microfone — apenas ouvindo)',
          details: micWarning,
        );
      } else {
        _emit(VoiceConnectionState.connected, 'Voz & Vídeo Conectados • WebRTC');
      }
      // Re-assert audio track enabled state after state transitions to connected
      _applyMicEnabled();
      pushVoiceState();
    } catch (e) {
      if (gen != _joinGeneration) return;
      await _safeCleanup(preserveErrorState: true);
      _emit(
        VoiceConnectionState.error,
        'Não foi possível conectar ao canal de voz',
        details: _cleanError(e),
      );
      rethrow;
    }
  }

  Future<void> _attachRemoteVideoRenderer(MediaStream stream, MediaStreamTrack track) async {
    // Go SFU sets stream.id as "cam:<userId>" or "screen:<userId>"
    String source = 'cam';
    String ownerId = stream.id;
    if (stream.id.startsWith('screen:')) {
      source = 'screen';
      ownerId = stream.id.substring('screen:'.length);
    } else if (stream.id.startsWith('cam:')) {
      source = 'cam';
      ownerId = stream.id.substring('cam:'.length);
    }

    final targetMap = source == 'screen' ? remoteScreenRenderers : remoteCameraRenderers;
    if (targetMap.containsKey(ownerId)) {
      targetMap[ownerId]!.srcObject = stream;
    } else {
      final renderer = RTCVideoRenderer();
      await renderer.initialize();
      renderer.srcObject = stream;
      targetMap[ownerId] = renderer;
    }

    track.onEnded = () async {
      final r = targetMap.remove(ownerId);
      try {
        r?.srcObject = null;
        await r?.dispose();
      } catch (_) {}
      onVideoStreamsChanged?.call();
    };

    onVideoStreamsChanged?.call();
  }

  Future<void> _attachAudioRenderer(MediaStream stream) async {
    if (_audioRenderers.containsKey(stream.id)) {
      _audioRenderers[stream.id]!.srcObject = stream;
      return;
    }
    try {
      final renderer = RTCVideoRenderer();
      await renderer.initialize();
      renderer.srcObject = stream;
      if (prefs.outputDeviceId != null && prefs.outputDeviceId!.isNotEmpty) {
        try {
          await renderer.audioOutput(prefs.outputDeviceId!);
        } catch (_) {}
      }
      _audioRenderers[stream.id] = renderer;
    } catch (_) {}
  }

  void _startPingLoop() {
    _pingTimer?.cancel();
    _sendPing();
    _pingTimer = Timer.periodic(const Duration(seconds: 8), (_) => _sendPing());
  }

  void _sendPing() {
    if (_ws == null) return;
    _lastPingSentMs = DateTime.now().millisecondsSinceEpoch;
    _sendSignal('ping', {'ts': _lastPingSentMs});
    unawaited(_refreshDirectP2PRtts());
  }

  void _startMicMeterLoop(int gen) {
    _meterTimer?.cancel();
    _meterTimer = Timer.periodic(const Duration(milliseconds: 130), (_) async {
      if (gen != _joinGeneration || _pc == null || !isMicGateOpen) {
        if (liveMicLevel != 0 || _vadSpeaking) {
          liveMicLevel = 0;
          _vadSpeaking = false;
          onLocalAudioActivity?.call(0, false);
        }
        return;
      }
      try {
        final scaled = await readPeerAudioLevel(_pc!);
        final nowSpeaking = pttMode ? pttPressed : (scaled >= prefs.vadThreshold);
        final speakingChanged = nowSpeaking != _vadSpeaking;
        liveMicLevel = scaled;
        _vadSpeaking = nowSpeaking;
        onLocalAudioActivity?.call(scaled, nowSpeaking);
        if (speakingChanged) {
          pushVoiceState();
        }
      } catch (_) {}
    });
  }

  static Future<int> readPeerAudioLevel(RTCPeerConnection pc) async {
    final reports = await pc.getStats();
    double maxLevel = 0.0;
    for (final r in reports) {
      if (r.type == 'media-source' ||
          r.type == 'outbound-rtp' ||
          r.type == 'ssrc' ||
          r.type == 'track') {
        final raw = r.values['audioLevel'] ?? r.values['audioInputLevel'];
        if (raw is num) {
          final norm = raw > 1.0 ? (raw / 32767.0) : raw.toDouble();
          if (norm > maxLevel) maxLevel = norm;
        } else if (raw != null) {
          final parsed = double.tryParse(raw.toString());
          if (parsed != null) {
            final norm = parsed > 1.0 ? (parsed / 32767.0) : parsed;
            if (norm > maxLevel) maxLevel = norm;
          }
        }
      }
    }
    return (maxLevel * 240).round().clamp(0, 100);
  }

  Future<void> waitForMediaReady({
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final c = _mediaConnectedCompleter;
    if (c == null || c.isCompleted) return;
    try {
      await c.future.timeout(timeout);
    } catch (_) {}
  }

  Future<void> _sendOffer() async {
    final pc = _pc;
    if (pc == null) return;
    final offer = await pc.createOffer({
      'offerToReceiveAudio': true,
      'offerToReceiveVideo': true,
    });
    final tunedSdp = _tuneOpusLowLatencySdp(offer.sdp);
    final tunedOffer = RTCSessionDescription(tunedSdp, offer.type);
    await pc.setLocalDescription(tunedOffer);
    _sendSignal('offer', {
      'sdp': _stripLoopbackCandidatesSdp(tunedSdp),
      'type': offer.type,
    });
  }

  Future<void> _handleSfuMessage(dynamic raw) async {
    if (raw is List<int>) {
      _handleInboundTunnelPacket(raw is Uint8List ? raw : Uint8List.fromList(raw));
      return;
    }

    try {
      final msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
      final type = msg['type']?.toString();
      final payload = msg['payload'];

      switch (type) {
        case 'answer':
          if (payload is Map<String, dynamic> && _pc != null) {
            final answer = RTCSessionDescription(
              _stripLoopbackCandidatesSdp(payload['sdp']?.toString()),
              payload['type']?.toString(),
            );
            await _pc!.setRemoteDescription(answer);
            _remoteDescriptionSet = true;
            await _injectBridgeCandidates(forceReinject: true);
            _applyMicEnabled();
            pushVoiceState();
          }
          break;
        case 'sfu_offer':
          if (payload is Map<String, dynamic> && _pc != null) {
            final offer = RTCSessionDescription(
              _stripLoopbackCandidatesSdp(payload['sdp']?.toString()),
              payload['type']?.toString() ?? 'offer',
            );
            await _pc!.setRemoteDescription(offer);
            _remoteDescriptionSet = true;
            final answer = await _pc!.createAnswer();
            final tunedSdp = _tuneOpusLowLatencySdp(answer.sdp);
            await _pc!.setLocalDescription(RTCSessionDescription(tunedSdp, answer.type));
            _sendSignal('client_answer', {
              'sdp': _stripLoopbackCandidatesSdp(tunedSdp),
              'type': answer.type,
            });
            await _injectBridgeCandidates(forceReinject: true);
            _applyMicEnabled();
          }
          break;
        case 'ice_candidate':
          if (payload is Map<String, dynamic> && _pc != null) {
            final candStr = payload['candidate']?.toString() ?? '';
            if (candStr.isEmpty || _isLoopbackCandidate(candStr)) break;
            final cand = RTCIceCandidate(
              candStr,
              payload['sdpMid']?.toString() ?? '0',
              (payload['sdpMLineIndex'] is num) ? (payload['sdpMLineIndex'] as num).toInt() : 0,
            );
            await _pc!.addCandidate(cand);
          }
          break;
        case 'track_ended':
          if (payload is Map<String, dynamic>) {
            final uid = payload['userId']?.toString() ?? '';
            final src = payload['source']?.toString() ?? 'cam';
            final map = src == 'screen' ? remoteScreenRenderers : remoteCameraRenderers;
            final r = map.remove(uid);
            try {
              r?.srcObject = null;
              await r?.dispose();
            } catch (_) {}
            onVideoStreamsChanged?.call();
          }
          break;
        case 'peer_joined':
          if (payload is Map<String, dynamic>) {
            final p = VoiceParticipant.fromJson(payload);
            _knownParticipants.removeWhere((x) => x.userId == p.userId);
            _knownParticipants.add(p);
            onParticipantsUpdated?.call(List<VoiceParticipant>.unmodifiable(_knownParticipants));
            unawaited(_syncDirectP2PMesh(_joinGeneration));
          }
          break;
        case 'participant_state':
          if (payload is Map<String, dynamic>) {
            final uid = payload['userId']?.toString() ?? '';
            if (uid.isEmpty) break;
            final idx = _knownParticipants.indexWhere((x) => x.userId == uid);
            if (idx >= 0) {
              final cur = _knownParticipants[idx];
              _knownParticipants[idx] = cur.copyWith(
                displayName: payload['displayName']?.toString(),
                avatarColor: payload['avatarColor']?.toString(),
                photoUrl: payload['photoUrl']?.toString() ?? cur.photoUrl,
                avatarFrame: payload['avatarFrame']?.toString() ?? cur.avatarFrame,
                roleColor: payload['roleColor']?.toString() ?? cur.roleColor,
                muted: payload['muted'] is bool ? payload['muted'] as bool : cur.muted,
                deafened:
                    payload['deafened'] is bool ? payload['deafened'] as bool : cur.deafened,
                speaking:
                    payload['speaking'] is bool ? payload['speaking'] as bool : cur.speaking,
                pttMode: payload['pttMode'] is bool ? payload['pttMode'] as bool : cur.pttMode,
                cameraOn:
                    payload['cameraOn'] is bool ? payload['cameraOn'] as bool : cur.cameraOn,
                screenSharing: payload['screenSharing'] is bool
                    ? payload['screenSharing'] as bool
                    : cur.screenSharing,
                audioLevel: (payload['audioLevel'] is num)
                    ? (payload['audioLevel'] as num).toInt()
                    : cur.audioLevel,
              );
            } else {
              _knownParticipants.add(VoiceParticipant.fromJson(payload));
            }
            onParticipantsUpdated?.call(List<VoiceParticipant>.unmodifiable(_knownParticipants));
          }
          break;
        case 'peer_left':
          if (payload is Map<String, dynamic>) {
            final uid = payload['userId']?.toString() ?? '';
            _knownParticipants.removeWhere((x) => x.userId == uid);
            onParticipantsUpdated?.call(List<VoiceParticipant>.unmodifiable(_knownParticipants));
            final link = _p2pLinks.remove(uid);
            if (link != null) {
              await link.dispose();
              _applyRemoteVolume();
            }
            for (final map in [remoteCameraRenderers, remoteScreenRenderers]) {
              final r = map.remove(uid);
              try {
                r?.srcObject = null;
                await r?.dispose();
              } catch (_) {}
            }
            onVideoStreamsChanged?.call();
          }
          break;
        case 'p2p_signal':
          if (payload is Map<String, dynamic>) {
            await _handleP2PSignal(_joinGeneration, payload);
          }
          break;
        case 'renegotiate':
          await _sendOffer();
          break;
        case 'kicked':
          final reason = (payload is Map<String, dynamic>)
              ? (payload['reason']?.toString() ?? 'Você foi removido do canal de voz.')
              : 'Você foi removido do canal de voz.';
          _joinGeneration++;
          await _safeCleanup();
          _emit(
            VoiceConnectionState.error,
            'Sessão de voz encerrada pela moderação',
            details: reason,
          );
          break;
        case 'room_state':
          if (payload is Map<String, dynamic>) {
            final list = (payload['participants'] as List<dynamic>? ?? [])
                .map((e) => VoiceParticipant.fromJson(e as Map<String, dynamic>))
                .toList();
            _knownParticipants
              ..clear()
              ..addAll(list);
            onParticipantsUpdated?.call(list);
            unawaited(_syncDirectP2PMesh(_joinGeneration));
          }
          break;
        case 'pong':
          if (_lastPingSentMs != null) {
            final sample = DateTime.now().millisecondsSinceEpoch - _lastPingSentMs!;
            lastRttMs = sample;
            if (sample > 0) {
              _recentRtts.add(sample);
              if (_recentRtts.length > 6) {
                _recentRtts.removeAt(0);
              }
            }
            if (state == VoiceConnectionState.connected) {
              _emit(
                VoiceConnectionState.connected,
                hasActiveP2PFastPath
                    ? 'Voz Conectada • Rota Direta P2P ⚡'
                    : 'Voz & Vídeo Conectados • WebRTC',
              );
            }
          }
          break;
        case 'soundboard_play':
          if (payload is Map<String, dynamic>) {
            onSoundboardPlayed?.call(payload);
          }
          break;
        case 'nettest_status':
        case 'nettest_bot_action':
        case 'nettest_result':
          if (payload is Map<String, dynamic> && type != null) {
            onNettestEvent?.call(type, payload);
          }
          break;
      }
    } catch (_) {}
  }

  void setMuted(bool value) {
    if (!micAvailable && !value) return;
    muted = value;
    if (value) {
      liveMicLevel = 0;
      _vadSpeaking = false;
    }
    _applyMicEnabled();
    pushVoiceState();
  }

  void setDeafened(bool value) {
    deafened = value;
    if (value) {
      muted = true;
      liveMicLevel = 0;
      _vadSpeaking = false;
    }
    _applyMicEnabled();
    _applyRemoteVolume();
    pushVoiceState();
  }

  void setPttMode(bool enabled) {
    pttMode = enabled;
    pttPressed = false;
    _vadSpeaking = false;
    _applyMicEnabled();
    pushVoiceState();
  }

  void setPttPressed(bool pressed) {
    if (!pttMode) return;
    pttPressed = pressed;
    _vadSpeaking = pressed;
    _applyMicEnabled();
    pushVoiceState();
  }

  void setLoopback(bool enabled) {
    loopback = enabled;
    pushVoiceState();
  }

  void startServerBotNettest() {
    _sendSignal('start_nettest', {});
  }

  void sendSoundboardSignal(Map<String, dynamic> payload) {
    _sendSignal('soundboard', payload);
  }

  void triggerPingSample() {
    _sendPing();
  }

  Future<({int inboundAudioPackets, int inboundAudioBytes, int? iceRttMs})>
      readInboundDiagnosticStats() async {
    final pc = _pc;
    if (pc == null) {
      return (inboundAudioPackets: 0, inboundAudioBytes: 0, iceRttMs: null);
    }
    int pkts = 0;
    int bytes = 0;
    int? rttMs;
    try {
      final reports = await pc.getStats();
      for (final r in reports) {
        if (r.type == 'inbound-rtp') {
          final kind = (r.values['kind'] ?? r.values['mediaType'] ?? '').toString();
          if (kind == 'audio' || kind.isEmpty) {
            final p = int.tryParse((r.values['packetsReceived'] ?? '0').toString()) ?? 0;
            final b = int.tryParse((r.values['bytesReceived'] ?? '0').toString()) ?? 0;
            pkts += p;
            bytes += b;
          }
        } else if (r.type == 'candidate-pair') {
          final st = (r.values['state'] ?? '').toString();
          final nominated = r.values['nominated'] == true || st == 'succeeded';
          if (nominated && r.values['currentRoundTripTime'] != null) {
            final sec = double.tryParse(r.values['currentRoundTripTime'].toString());
            if (sec != null && sec > 0) {
              rttMs = (sec * 1000).round();
            }
          }
        }
      }
    } catch (_) {}
    return (inboundAudioPackets: pkts, inboundAudioBytes: bytes, iceRttMs: rttMs);
  }

  void _applyMicEnabled() {
    final allow = isMicGateOpen;
    final tracks = _localStream?.getAudioTracks() ?? const [];
    for (final t in tracks) {
      try {
        t.enabled = allow;
      } catch (_) {}
    }
  }

  void _applyRemoteVolume() {
    final baseVol = deafened ? 0.0 : prefs.outputVolume;
    _remoteAudioStreams.forEach((streamId, stream) {
      String? ownerId;
      if (streamId.startsWith('audio:')) {
        ownerId = streamId.substring('audio:'.length);
      }
      final mult = ownerId != null ? peerVolumeFor(ownerId) : 1.0;
      final bypassedByP2p =
          ownerId != null && (_p2pLinks[ownerId]?.isDeliveringAudio ?? false);
      final effectiveSfuVol = bypassedByP2p ? 0.0 : (baseVol * mult).clamp(0.0, 4.0);
      for (final track in stream.getAudioTracks()) {
        try {
          track.enabled = !deafened && !bypassedByP2p && mult > 0.001;
          Helper.setVolume(effectiveSfuVol, track);
        } catch (_) {}
      }
    });

    for (final link in _p2pLinks.values) {
      final p2pStream = link.remoteStream;
      if (p2pStream == null) continue;
      final mult = peerVolumeFor(link.peerId);
      final activeVol =
          link.isDeliveringAudio ? (baseVol * mult).clamp(0.0, 4.0) : 0.0;
      for (final track in p2pStream.getAudioTracks()) {
        try {
          track.enabled = !deafened && link.isDeliveringAudio && mult > 0.001;
          Helper.setVolume(activeVol, track);
        } catch (_) {}
      }
    }
  }

  void pushVoiceState() {
    if (!connected) return;
    _sendSignal('voice_state', {
      'muted': muted,
      'deafened': deafened,
      'speaking': isActivelySpeaking,
      'pttMode': pttMode,
      'loopback': loopback,
      'cameraOn': cameraOn,
      'screenSharing': screenSharing,
      'audioLevel': liveMicLevel,
    });
  }

  void _sendSignal(String type, Map<String, dynamic> payload) {
    final ws = _ws;
    if (ws == null) return;
    try {
      ws.sink.add(jsonEncode({'type': type, 'payload': payload}));
    } catch (_) {}
  }

  Future<void> leave() async {
    _joinGeneration++;
    await _safeCleanup();
    _emit(VoiceConnectionState.disconnected, '');
  }

  Future<void> _safeCleanup({bool preserveErrorState = false}) async {
    if (!preserveErrorState) {
      activeChannelId = null;
    }
    pttPressed = false;
    loopback = false;
    cameraOn = false;
    screenSharing = false;
    liveMicLevel = 0;
    _vadSpeaking = false;

    _pingTimer?.cancel();
    _pingTimer = null;
    _meterTimer?.cancel();
    _meterTimer = null;
    _p2pWatchdogTimer?.cancel();
    _p2pWatchdogTimer = null;
    _localMicReadyCompleter = null;

    final sub = _wsSub;
    _wsSub = null;
    final ws = _ws;
    _ws = null;
    final p2pList = _p2pLinks.values.toList();
    _p2pLinks.clear();
    _knownParticipants.clear();
    _recentRtts.clear();
    final bridges = _udpBridges.values.toList();
    _udpBridges.clear();
    _stunTxRoutes.clear();
    _pendingInboundTunnelPkts.clear();
    _preferredBridge = null;
    _nominatedBridge = null;
    _remoteDescriptionSet = false;
    _mediaConnectedCompleter = null;
    final local = _localStream;
    _localStream = null;
    final cam = _cameraStream;
    _cameraStream = null;
    final scr = _screenStream;
    _screenStream = null;
    _cameraSender = null;
    _screenSender = null;
    final pc = _pc;
    _pc = null;

    final allRenderers = <RTCVideoRenderer>[
      if (localCameraRenderer != null) localCameraRenderer!,
      if (localScreenRenderer != null) localScreenRenderer!,
      ...remoteCameraRenderers.values,
      ...remoteScreenRenderers.values,
      ..._audioRenderers.values,
    ];
    localCameraRenderer = null;
    localScreenRenderer = null;
    remoteCameraRenderers.clear();
    remoteScreenRenderers.clear();
    _audioRenderers.clear();
    _remoteAudioStreams.clear();

    try {
      await sub?.cancel();
    } catch (_) {}
    for (final b in bridges) {
      await b.close();
    }
    for (final p2p in p2pList) {
      await p2p.dispose();
    }
    try {
      await ws?.sink.close();
    } catch (_) {}

    for (final r in allRenderers) {
      try {
        r.srcObject = null;
        await r.dispose();
      } catch (_) {}
    }

    _quietStopStream(local);
    _quietStopStream(cam);
    _quietStopStream(scr);

    try {
      await pc?.close();
    } catch (_) {}
  }

  static void _quietStopStream(MediaStream? stream) {
    if (stream == null) return;
    try {
      for (final t in stream.getTracks()) {
        try {
          t.enabled = false;
          t.stop();
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<WebSocketChannel> _connectLowLatencyWs(
    Uri uri,
    Duration timeout,
  ) async {
    try {
      final client = HttpClient();
      client.connectionTimeout = timeout;
      client.connectionFactory = (Uri target, String? proxyHost, int? proxyPort) {
        final isSecure = target.scheme == 'https' || target.scheme == 'wss';
        final port = target.hasPort ? target.port : (isSecure ? 443 : 80);
        final fut = Socket.connect(target.host, port, timeout: timeout).then<Socket>(
          (rawSock) async {
            try {
              rawSock.setOption(SocketOption.tcpNoDelay, true);
            } catch (_) {}
            if (isSecure) {
              return SecureSocket.secure(rawSock, host: target.host);
            }
            return rawSock;
          },
        );
        return Future.value(ConnectionTask.fromSocket(fut, () {}));
      };
      final ioWs = await WebSocket.connect(
        uri.toString(),
        customClient: client,
      ).timeout(timeout);
      ioWs.pingInterval = const Duration(seconds: 15);
      return IOWebSocketChannel(ioWs);
    } catch (_) {
      final ws = WebSocketChannel.connect(uri);
      await ws.ready.timeout(
        timeout,
        onTimeout: () => throw TimeoutException(
          'Tempo esgotado ao conectar no SFU (${uri.host}:${uri.port}).',
        ),
      );
      return ws;
    }
  }

  static String _extractUserIdFromVoiceJwt(String jwt) {
    try {
      final parts = jwt.split('.');
      if (parts.length != 3) return '';
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final map = jsonDecode(decoded);
      if (map is Map && map['sub'] != null) {
        return map['sub'].toString();
      }
    } catch (_) {}
    return '';
  }

  static String? _tuneOpusLowLatencySdp(String? sdp) {
    if (sdp == null || sdp.isEmpty) return sdp;
    final ptMatch = RegExp(
      r'a=rtpmap:(\d+)\s+opus/48000',
      caseSensitive: false,
    ).firstMatch(sdp);
    if (ptMatch == null) return sdp;
    final pt = ptMatch.group(1)!;
    final lines = sdp.split('\n');
    final prefix = 'a=fmtp:$pt ';
    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trimRight();
      if (trimmed.startsWith(prefix)) {
        var extra = '';
        if (!trimmed.contains('ptime=')) {
          extra += ';ptime=10';
        }
        if (!trimmed.contains('usedtx=')) {
          extra += ';usedtx=0';
        }
        if (!trimmed.contains('stereo=')) {
          extra += ';stereo=0;sprop-stereo=0';
        }
        if (!trimmed.contains('maxaveragebitrate=')) {
          extra += ';maxaveragebitrate=40000';
        }
        if (extra.isNotEmpty) {
          final hasCr = lines[i].endsWith('\r');
          lines[i] = '$trimmed$extra${hasCr ? '\r' : ''}';
        }
      }
    }
    return lines.join('\n');
  }

  void _sendP2PSignal(String targetUserId, String sigType, Map<String, dynamic> data) {
    _sendSignal('p2p_signal', {
      'targetUserId': targetUserId,
      'sigType': sigType,
      'data': data,
    });
  }

  Future<void> _waitForLocalMicReady() async {
    final c = _localMicReadyCompleter;
    if (c == null || c.isCompleted) return;
    try {
      await c.future.timeout(const Duration(milliseconds: 1800));
    } catch (_) {}
  }

  void _startP2PWatchdogLoop(int gen) {
    _p2pWatchdogTimer?.cancel();
    _p2pWatchdogTimer = Timer.periodic(const Duration(seconds: 7), (_) async {
      if (gen != _joinGeneration || !connected) return;
      bool needsRetry = false;
      for (final entry in _p2pLinks.entries.toList()) {
        if (!entry.value.isDeliveringAudio) {
          final st = entry.value.pc.connectionState;
          if (st == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
              st == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
              st == RTCPeerConnectionState.RTCPeerConnectionStateClosed ||
              st == null) {
            final stale = _p2pLinks.remove(entry.key);
            await stale?.dispose();
            needsRetry = true;
          }
        }
      }
      if (needsRetry || _p2pLinks.isEmpty) {
        await _syncDirectP2PMesh(gen);
      }
    });
  }

  Future<void> _syncDirectP2PMesh(int gen) async {
    await _waitForLocalMicReady();
    if (gen != _joinGeneration || _selfUserId.isEmpty) return;
    final humanPeers = _knownParticipants
        .map((p) => p.userId)
        .where((id) => id.isNotEmpty && id != _selfUserId && !id.startsWith('bot-'))
        .toSet();

    // Remove P2P links for peers who left
    final stale = _p2pLinks.keys.where((id) => !humanPeers.contains(id)).toList();
    for (final id in stale) {
      final link = _p2pLinks.remove(id);
      await link?.dispose();
    }
    if (stale.isNotEmpty) {
      _applyRemoteVolume();
    }

    // Direct P2P mesh is optimal for 2..6 participants in a call
    if (humanPeers.isEmpty || humanPeers.length > 5) return;

    for (final otherId in humanPeers) {
      if (_p2pLinks.containsKey(otherId)) continue;
      // Deterministic tie-breaker so only one peer sends the initial P2P offer
      if (_selfUserId.compareTo(otherId) < 0) {
        await _initiateDirectP2POffer(gen, otherId);
      }
    }
  }

  Future<_DirectP2PLink?> _getOrCreateP2PLink(int gen, String otherId) async {
    if (gen != _joinGeneration) return null;
    if (_p2pLinks.containsKey(otherId)) return _p2pLinks[otherId];

    final iceList = _activeIceServers.isNotEmpty
        ? _activeIceServers
        : <Map<String, dynamic>>[
            {'urls': 'stun:stun.cloudflare.com:3478'},
            {'urls': 'stun:stun.l.google.com:19302'},
          ];

    final p2pPc = await createPeerConnection({
      'iceServers': iceList,
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
    });
    if (gen != _joinGeneration) {
      try {
        await p2pPc.close();
      } catch (_) {}
      return null;
    }

    final link = _DirectP2PLink(peerId: otherId, pc: p2pPc);
    _p2pLinks[otherId] = link;

    final local = _localStream;
    if (local != null) {
      for (final track in local.getAudioTracks()) {
        try {
          await p2pPc.addTrack(track, local);
        } catch (_) {}
      }
    }

    p2pPc.onIceCandidate = (RTCIceCandidate cand) {
      if (gen != _joinGeneration) return;
      final cStr = cand.candidate;
      if (cStr == null || cStr.isEmpty) return;
      _sendP2PSignal(otherId, 'ice', {
        'candidate': cStr,
        'sdpMid': cand.sdpMid ?? '0',
        'sdpMLineIndex': cand.sdpMLineIndex ?? 0,
      });
    };

    p2pPc.onTrack = (RTCTrackEvent event) async {
      if (gen != _joinGeneration || _p2pLinks[otherId] != link) return;
      if (event.track.kind != 'audio') return;
      MediaStream stream;
      if (event.streams.isNotEmpty) {
        stream = event.streams.first;
      } else {
        stream = await createLocalMediaStream('p2p-audio-$otherId');
        await stream.addTrack(event.track);
      }
      link.remoteStream = stream;
      if (link.renderer == null) {
        final r = RTCVideoRenderer();
        await r.initialize();
        if (prefs.outputDeviceId != null && prefs.outputDeviceId!.isNotEmpty) {
          try {
            await r.audioOutput(prefs.outputDeviceId!);
          } catch (_) {}
        }
        link.renderer = r;
      }
      link.renderer!.srcObject = stream;
      _applyRemoteVolume();
    };

    p2pPc.onConnectionState = (RTCPeerConnectionState st) {
      if (gen != _joinGeneration || _p2pLinks[otherId] != link) return;
      final nowConnected = st == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
      if (link.connected != nowConnected) {
        link.connected = nowConnected;
        _applyRemoteVolume();
        if (nowConnected) {
          unawaited(_refreshDirectP2PRtts());
        } else if (state == VoiceConnectionState.connected) {
          _emit(
            VoiceConnectionState.connected,
            hasActiveP2PFastPath
                ? 'Voz Conectada • Rota Direta P2P ⚡'
                : 'Voz & Vídeo Conectados • WebRTC',
          );
        }
      }
    };

    return link;
  }

  Future<void> _initiateDirectP2POffer(int gen, String otherId) async {
    try {
      final link = await _getOrCreateP2PLink(gen, otherId);
      if (link == null || gen != _joinGeneration) return;
      final offer = await link.pc.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': false,
      });
      final tuned = _tuneOpusLowLatencySdp(offer.sdp);
      await link.pc.setLocalDescription(RTCSessionDescription(tuned, offer.type));
      _sendP2PSignal(otherId, 'offer', {'sdp': tuned, 'type': offer.type});
    } catch (_) {}
  }

  Future<void> _handleP2PSignal(int gen, Map<String, dynamic> payload) async {
    await _waitForLocalMicReady();
    if (gen != _joinGeneration) return;
    final fromId = payload['fromUserId']?.toString() ?? '';
    final sigType = payload['sigType']?.toString() ?? '';
    final data = payload['data'];
    if (fromId.isEmpty || fromId == _selfUserId || data is! Map) return;
    final map = data.map((k, v) => MapEntry(k.toString(), v));

    try {
      if (sigType == 'offer') {
        final existing = _p2pLinks.remove(fromId);
        await existing?.dispose();
        final link = await _getOrCreateP2PLink(gen, fromId);
        if (link == null || gen != _joinGeneration) return;
        await link.pc.setRemoteDescription(
          RTCSessionDescription(map['sdp']?.toString(), map['type']?.toString() ?? 'offer'),
        );
        link.remoteDescSet = true;
        for (final c in link.pendingCandidates) {
          try {
            await link.pc.addCandidate(c);
          } catch (_) {}
        }
        link.pendingCandidates.clear();
        final ans = await link.pc.createAnswer();
        final tuned = _tuneOpusLowLatencySdp(ans.sdp);
        await link.pc.setLocalDescription(RTCSessionDescription(tuned, ans.type));
        _sendP2PSignal(fromId, 'answer', {'sdp': tuned, 'type': ans.type});
      } else if (sigType == 'answer') {
        final link = _p2pLinks[fromId];
        if (link == null) return;
        await link.pc.setRemoteDescription(
          RTCSessionDescription(map['sdp']?.toString(), map['type']?.toString() ?? 'answer'),
        );
        link.remoteDescSet = true;
        for (final c in link.pendingCandidates) {
          try {
            await link.pc.addCandidate(c);
          } catch (_) {}
        }
        link.pendingCandidates.clear();
      } else if (sigType == 'ice') {
        final link = _p2pLinks[fromId] ?? await _getOrCreateP2PLink(gen, fromId);
        if (link == null) return;
        final cStr = map['candidate']?.toString() ?? '';
        if (cStr.isEmpty) return;
        final cand = RTCIceCandidate(
          cStr,
          map['sdpMid']?.toString() ?? '0',
          (map['sdpMLineIndex'] is num) ? (map['sdpMLineIndex'] as num).toInt() : 0,
        );
        if (link.remoteDescSet) {
          await link.pc.addCandidate(cand);
        } else {
          link.pendingCandidates.add(cand);
        }
      }
    } catch (_) {}
  }

  Future<void> _refreshDirectP2PRtts() async {
    bool updated = false;
    for (final link in _p2pLinks.values) {
      if (!link.connected) continue;
      try {
        final reports = await link.pc.getStats();
        for (final r in reports) {
          if (r.type == 'candidate-pair') {
            final st = (r.values['state'] ?? '').toString();
            final nominated = r.values['nominated'] == true || st == 'succeeded';
            if (nominated && r.values['currentRoundTripTime'] != null) {
              final sec = double.tryParse(r.values['currentRoundTripTime'].toString());
              if (sec != null && sec > 0) {
                link.rttMs = (sec * 1000).round().clamp(1, 999);
                updated = true;
              }
            }
          }
        }
      } catch (_) {}
    }
    if (updated && state == VoiceConnectionState.connected) {
      _emit(
        VoiceConnectionState.connected,
        hasActiveP2PFastPath
            ? 'Voz Conectada • Rota Direta P2P ⚡'
            : 'Voz & Vídeo Conectados • WebRTC',
      );
    }
  }

  Future<void> _ensureLocalUdpBridge(int gen, String ip, int libwebrtcPort) async {
    if (gen != _joinGeneration) return;
    final existing = _udpBridges[ip];
    if (existing != null) {
      existing.libwebrtcPort = libwebrtcPort;
      if (_remoteDescriptionSet && !existing.candidateInjected) {
        await _injectBridgeCandidates();
      }
      return;
    }

    try {
      final sock = await RawDatagramSocket.bind(InternetAddress(ip), 0);
      if (gen != _joinGeneration) {
        sock.close();
        return;
      }

      final score = _scoreHostIp(ip);
      late final _LocalUdpBridge entry;
      final sub = sock.listen((event) {
        if (event != RawSocketEvent.read || gen != _joinGeneration) return;
        Datagram? dg;
        while ((dg = sock.receive()) != null) {
          final data = dg!.data;
          if (data.isEmpty) continue;
          entry.libwebrtcPort = dg.port;
          if (_isStunPacket(data)) {
            final txKey = _stunTxIdHex(data);
            _stunTxRoutes[txKey] = entry;
            if (_stunTxRoutes.length > 160) {
              _stunTxRoutes.remove(_stunTxRoutes.keys.first);
            }
          } else if ((data[0] >= 20 && data[0] <= 63) ||
              (data[0] >= 128 && data[0] <= 191)) {
            _nominatedBridge = entry;
          }
          try {
            _ws?.sink.add(data);
          } catch (_) {}
        }
      });

      entry = _LocalUdpBridge(
        hostIp: ip,
        libwebrtcPort: libwebrtcPort,
        socket: sock,
        sub: sub,
        score: score,
        priority: 2130706300 + score,
      );
      _udpBridges[ip] = entry;
      _recomputePreferredBridge();
      _flushPendingInboundTunnelPkts();
      if (_remoteDescriptionSet) {
        await _injectBridgeCandidates();
      }
    } catch (_) {}
  }

  void _recomputePreferredBridge() {
    _LocalUdpBridge? best;
    for (final b in _udpBridges.values) {
      if (best == null || b.score > best.score) {
        best = b;
      }
    }
    _preferredBridge = best;
  }

  Future<void> _injectBridgeCandidates({bool forceReinject = false}) async {
    final pc = _pc;
    if (pc == null || !_remoteDescriptionSet) return;
    int idx = 1;
    for (final b in _udpBridges.values) {
      if (b.candidateInjected && !forceReinject) {
        idx++;
        continue;
      }
      b.candidateInjected = true;
      final cand = RTCIceCandidate(
        'candidate:8888$idx 1 udp ${b.priority} ${b.hostIp} ${b.socket.port} typ host',
        '0',
        0,
      );
      idx++;
      try {
        await pc.addCandidate(cand);
      } catch (_) {}
    }
  }

  void _handleInboundTunnelPacket(Uint8List pkt) {
    if (pkt.isEmpty) return;
    _LocalUdpBridge? target;
    if (_isStunPacket(pkt)) {
      target = _stunTxRoutes[_stunTxIdHex(pkt)];
    }
    target ??= _nominatedBridge ?? _preferredBridge;
    if (target == null) {
      if (_pendingInboundTunnelPkts.length < 48) {
        _pendingInboundTunnelPkts.add(pkt);
      }
      return;
    }
    target.sendToLibwebrtc(pkt);
  }

  void _flushPendingInboundTunnelPkts() {
    final target = _nominatedBridge ?? _preferredBridge;
    if (target == null || _pendingInboundTunnelPkts.isEmpty) return;
    final copy = List<Uint8List>.from(_pendingInboundTunnelPkts);
    _pendingInboundTunnelPkts.clear();
    for (final pkt in copy) {
      target.sendToLibwebrtc(pkt);
    }
  }

  Future<void> _ensureMdnsFallbackBridges(int gen, int libwebrtcPort) async {
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final nic in ifaces) {
        for (final addr in nic.addresses) {
          final ip = addr.address;
          if (ip.isEmpty || ip == '0.0.0.0' || ip.startsWith('169.254.')) {
            continue;
          }
          await _ensureLocalUdpBridge(gen, ip, libwebrtcPort);
        }
      }
    } catch (_) {}
  }

  static ({String address, int port, bool isIpv4Literal})? _parseHostUdpCandidate(
    String rawCand,
  ) {
    var trimmed = rawCand.trim();
    if (trimmed.startsWith('a=')) {
      trimmed = trimmed.substring(2);
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length < 8) return null;
    if (parts[1] != '1') return null;
    if (parts[2].toLowerCase() != 'udp') return null;
    if (parts[6].toLowerCase() != 'typ' || parts[7].toLowerCase() != 'host') {
      return null;
    }
    final addr = parts[4];
    final port = int.tryParse(parts[5]);
    if (port == null || port <= 0 || port > 65535) return null;
    if (RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(addr)) {
      if (addr == '0.0.0.0' || addr.startsWith('169.254.')) return null;
      return (address: addr, port: port, isIpv4Literal: true);
    }
    if (addr.endsWith('.local')) {
      return (address: addr, port: port, isIpv4Literal: false);
    }
    return null;
  }

  static int _scoreHostIp(String ip) {
    if (ip.startsWith('192.168.')) return 100;
    if (ip.startsWith('172.')) return 90;
    if (ip.startsWith('10.')) return 85;
    if (ip == '127.0.0.1') return 70;
    if (ip.startsWith('26.')) return 35;
    return 60;
  }

  static bool _isLoopbackCandidate(String cand) {
    return cand.contains(' 127.0.0.1 ') || cand.contains(' ::1 ');
  }

  static String? _stripLoopbackCandidatesSdp(String? sdp) {
    if (sdp == null ||
        sdp.isEmpty ||
        (!sdp.contains('127.0.0.1') && !sdp.contains('::1'))) {
      return sdp;
    }
    final lines = sdp.split('\n');
    final filtered = <String>[];
    for (final line in lines) {
      final t = line.trim();
      if (t.startsWith('a=candidate:') &&
          (t.contains(' 127.0.0.1 ') || t.contains(' ::1 '))) {
        continue;
      }
      filtered.add(line);
    }
    return filtered.join('\n');
  }

  static bool _isStunPacket(Uint8List data) {
    return data.length >= 20 &&
        (data[0] & 0xC0) == 0x00 &&
        data[4] == 0x21 &&
        data[5] == 0x12 &&
        data[6] == 0xA4 &&
        data[7] == 0x42;
  }

  static String _stunTxIdHex(Uint8List data) {
    final sb = StringBuffer();
    for (var i = 8; i < 20; i++) {
      sb.write(data[i].toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  String _cleanError(Object e) {
    return SecuritySanitizer.redact(e);
  }
}

class LocalMicLoopbackTester {
  RTCPeerConnection? _senderPc;
  RTCPeerConnection? _receiverPc;
  MediaStream? _micStream;
  RTCVideoRenderer? _renderer;
  Timer? _meterTimer;
  bool running = false;

  Future<void> start({
    required VoiceService voiceService,
    required void Function(int level) onLevel,
    required void Function(String error) onError,
  }) async {
    await stop();
    try {
      if (voiceService.prefs.outputDeviceId != null &&
          voiceService.prefs.outputDeviceId!.isNotEmpty) {
        try {
          await Helper.selectAudioOutput(voiceService.prefs.outputDeviceId!);
        } catch (_) {}
      }

      final stream = await navigator.mediaDevices.getUserMedia({
        'audio': voiceService.buildAudioConstraints(overrideEchoCancellation: false),
        'video': false,
      });
      _micStream = stream;

      final sender = await createPeerConnection({'iceServers': <Map<String, dynamic>>[]});
      final receiver = await createPeerConnection({'iceServers': <Map<String, dynamic>>[]});
      _senderPc = sender;
      _receiverPc = receiver;

      sender.onIceCandidate = (c) {
        if (c.candidate != null) receiver.addCandidate(c);
      };
      receiver.onIceCandidate = (c) {
        if (c.candidate != null) sender.addCandidate(c);
      };

      receiver.onTrack = (event) async {
        MediaStream? remote;
        if (event.streams.isNotEmpty) {
          remote = event.streams.first;
        } else {
          remote = await createLocalMediaStream('loopback-out');
          await remote.addTrack(event.track);
        }
        for (final t in remote.getAudioTracks()) {
          try {
            Helper.setVolume(voiceService.prefs.outputVolume, t);
          } catch (_) {}
        }
        final r = RTCVideoRenderer();
        await r.initialize();
        r.srcObject = remote;
        if (voiceService.prefs.outputDeviceId != null &&
            voiceService.prefs.outputDeviceId!.isNotEmpty) {
          try {
            await r.audioOutput(voiceService.prefs.outputDeviceId!);
          } catch (_) {}
        }
        _renderer = r;
      };

      for (final track in stream.getAudioTracks()) {
        await sender.addTrack(track, stream);
      }

      final offer = await sender.createOffer({'offerToReceiveAudio': false});
      await sender.setLocalDescription(offer);
      await receiver.setRemoteDescription(offer);
      final answer = await receiver.createAnswer({'offerToReceiveAudio': true});
      await receiver.setLocalDescription(answer);
      await sender.setRemoteDescription(answer);

      running = true;
      _meterTimer = Timer.periodic(const Duration(milliseconds: 100), (_) async {
        if (!running || _senderPc == null) return;
        try {
          final lvl = await VoiceService.readPeerAudioLevel(_senderPc!);
          onLevel(lvl);
        } catch (_) {}
      });
    } catch (e) {
      await stop();
      onError(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> stop() async {
    running = false;
    _meterTimer?.cancel();
    _meterTimer = null;

    final r = _renderer;
    _renderer = null;
    final stream = _micStream;
    _micStream = null;
    final s = _senderPc;
    _senderPc = null;
    final rec = _receiverPc;
    _receiverPc = null;

    try {
      r?.srcObject = null;
      await r?.dispose();
    } catch (_) {}
    VoiceService._quietStopStream(stream);
    try {
      await s?.close();
    } catch (_) {}
    try {
      await rec?.close();
    } catch (_) {}
  }
}
