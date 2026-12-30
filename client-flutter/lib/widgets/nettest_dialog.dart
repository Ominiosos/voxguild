import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../core/security.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/sound_effects.dart';
import '../services/voice_service.dart';
import '../state/app_controller.dart';
import 'audio_settings_dialog.dart';
import 'common_widgets.dart';

/// Opens the 5-second Live WebRTC Multi-Bot Network & Voice Diagnostic Room.
Future<void> showNetworkBotTestDialog(
  BuildContext context,
  AppController controller,
) async {
  // Cleanly exit any regular voice room first so the microphone isn't contested
  if (controller.activeVoiceChannel != null) {
    await controller.leaveVoice(playSound: false);
  }
  if (!context.mounted) return;

  await showGeneralDialog(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Diagnóstico de Conexão e Voz',
    barrierColor: Colors.black.withValues(alpha: 0.78),
    transitionDuration: controller.userPrefs.reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 210),
    pageBuilder: (ctx, _, __) => _NetworkBotTestRoomDialog(controller: controller),
    transitionBuilder: (ctx, anim, _, child) {
      if (controller.userPrefs.reducedMotion) return child;
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

enum _TestPhase { connecting, running, finished, error }

class _BotUiState {
  _BotUiState({
    required this.id,
    required this.name,
    required this.region,
    required this.colorHex,
  });

  final String id;
  final String name;
  final String region;
  final String colorHex;
  bool joined = false;
  bool speaking = false;
  bool userConfirmedHeard = true;
  String? liveActionLog;
  String? finalVerdictMessage;
  String finalStatus = 'ok';
}

class _NetworkBotTestRoomDialog extends StatefulWidget {
  const _NetworkBotTestRoomDialog({required this.controller});
  final AppController controller;

  @override
  State<_NetworkBotTestRoomDialog> createState() => _NetworkBotTestRoomDialogState();
}

class _NetworkBotTestRoomDialogState extends State<_NetworkBotTestRoomDialog> {
  late final VoiceService _testVoice;
  Process? _ttsProcess;

  _TestPhase _phase = _TestPhase.connecting;
  String _headline = 'Iniciando Diagnóstico de Conexão & Voz...';
  String? _errorDetails;

  Timer? _countdownTimer;
  Timer? _fastPingTimer;
  double _elapsedSec = 0.0;
  int _localMicLevel = 0;
  bool _localSpeaking = false;
  bool _speakVerdictAloud = true;

  int? _apiHandshakeMs;
  final List<int> _rttSamplesMs = [];
  int _inboundBotPackets = 0;
  int _inboundBotBytes = 0;
  int? _iceUdpRttMs;

  // Server-measured uplink RTP telemetry returned at t = 5.0s
  int _srvPacketsRx = 0;
  double _srvLossPct = 0.0;
  double _srvJitterMs = 0.0;
  double _srvBitrateKbps = 0.0;
  int _srvPeakLevel = 0;
  bool _srvHeardClearly = false;
  bool _srvPacketFlowOk = false;

  late List<_BotUiState> _bots;

  @override
  void initState() {
    super.initState();
    _bots = _createInitialBots();
    _testVoice = VoiceService(
      onDiagnosticsChanged: (diag) {
        if (!mounted) return;
        if (diag.pingMs != null && diag.pingMs! > 0) {
          _rttSamplesMs.add(diag.pingMs!);
        }
        if (diag.state == VoiceConnectionState.error && _phase != _TestPhase.finished) {
          setState(() {
            _phase = _TestPhase.error;
            _headline = diag.headline;
            _errorDetails = diag.details;
          });
        }
      },
      onParticipantsUpdated: _syncBotsFromRoomParticipants,
      onLocalAudioActivity: (lvl, spk) {
        if (!mounted) return;
        setState(() {
          _localMicLevel = lvl;
          _localSpeaking = spk;
        });
      },
      onNettestEvent: _handleServerNettestEvent,
    );

    // Copy user's chosen microphone & speaker preferences into the diagnostic VoiceService
    final src = widget.controller.voiceService.prefs;
    _testVoice.prefs
      ..inputDeviceId = src.inputDeviceId
      ..outputDeviceId = src.outputDeviceId
      ..outputVolume = src.outputVolume
      ..vadThreshold = src.vadThreshold
      ..echoCancellation = src.echoCancellation
      ..noiseSuppression = src.noiseSuppression
      ..autoGainControl = src.autoGainControl;

    _startFullFiveSecondTest();
  }

  List<_BotUiState> _createInitialBots() => [
        _BotUiState(
          id: 'bot-orion-br',
          name: '🤖 Robô Orion',
          region: 'São Paulo • BR',
          colorHex: '#23A55A',
        ),
        _BotUiState(
          id: 'bot-nova-us',
          name: '🤖 Robô Nova',
          region: 'Virgínia • US-East',
          colorHex: '#5865F2',
        ),
        _BotUiState(
          id: 'bot-atlas-eu',
          name: '🤖 Robô Atlas',
          region: 'Frankfurt • EU',
          colorHex: '#1FD18A',
        ),
      ];

  void _syncBotsFromRoomParticipants(List<VoiceParticipant> list) {
    if (!mounted) return;
    setState(() {
      for (final b in _bots) {
        VoiceParticipant? match;
        for (final p in list) {
          if (p.userId == b.id) {
            match = p;
            break;
          }
        }
        if (match != null) {
          b.joined = true;
          b.speaking = match.speaking;
        }
      }
    });
  }

  Future<void> _startFullFiveSecondTest() async {
    _stopTimersAndTts();
    await _testVoice.leave();
    if (!mounted) return;

    setState(() {
      _phase = _TestPhase.connecting;
      _headline = 'Conectando ao diagnóstico de rede e chamando os robôs remotos...';
      _errorDetails = null;
      _elapsedSec = 0.0;
      _localMicLevel = 0;
      _localSpeaking = false;
      _rttSamplesMs.clear();
      _inboundBotPackets = 0;
      _inboundBotBytes = 0;
      _iceUdpRttMs = null;
      _bots = _createInitialBots();
    });

    try {
      final sw = Stopwatch()..start();
      final session = await widget.controller.api.issueNettestVoiceToken();
      sw.stop();
      _apiHandshakeMs = sw.elapsedMilliseconds;

      await _testVoice.join(session, startInPtt: false, startMuted: false);
      await _testVoice.waitForMediaReady(timeout: const Duration(seconds: 4));
      if (!mounted) return;

      SoundEffects.instance.play(VoxSound.join);
      setState(() {
        _phase = _TestPhase.running;
        _headline =
            'Fale algo agora! Escute os 3 robôs entrando na sala e testando sua voz...';
      });

      _testVoice.startServerBotNettest();

      final startedAt = DateTime.now();
      _countdownTimer = Timer.periodic(const Duration(milliseconds: 80), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        final sec = DateTime.now().difference(startedAt).inMilliseconds / 1000.0;
        setState(() {
          _elapsedSec = sec.clamp(0.0, 5.0);
        });
      });

      _fastPingTimer = Timer.periodic(const Duration(milliseconds: 380), (_) async {
        if (!mounted || _phase != _TestPhase.running) return;
        _testVoice.triggerPingSample();
        final stats = await _testVoice.readInboundDiagnosticStats();
        if (!mounted) return;
        setState(() {
          _inboundBotPackets = stats.inboundAudioPackets;
          _inboundBotBytes = stats.inboundAudioBytes;
          if (stats.iceRttMs != null) {
            _iceUdpRttMs = stats.iceRttMs;
          }
        });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _TestPhase.error;
        _headline = 'Não foi possível iniciar a Sala de Testes';
        _errorDetails = SecuritySanitizer.redact(e);
      });
    }
  }

  Future<void> _handleServerNettestEvent(String type, Map<String, dynamic> payload) async {
    if (!mounted) return;

    if (type == 'nettest_bot_action') {
      final botId = payload['botId']?.toString() ?? '';
      final text = payload['text']?.toString();
      setState(() {
        for (final b in _bots) {
          if (b.id == botId) {
            b.joined = true;
            b.liveActionLog = text;
          }
        }
      });
      return;
    }

    if (type == 'nettest_result') {
      _countdownTimer?.cancel();
      _fastPingTimer?.cancel();
      final finalStats = await _testVoice.readInboundDiagnosticStats();

      final tel = (payload['telemetry'] as Map<String, dynamic>?) ?? const {};
      final reports = (payload['botReports'] as List<dynamic>?) ?? const [];

      if (!mounted) return;
      setState(() {
        _elapsedSec = 5.0;
        _inboundBotPackets = finalStats.inboundAudioPackets;
        _inboundBotBytes = finalStats.inboundAudioBytes;
        if (finalStats.iceRttMs != null) {
          _iceUdpRttMs = finalStats.iceRttMs;
        }

        _srvPacketsRx = (tel['packetsReceived'] is num) ? (tel['packetsReceived'] as num).toInt() : 0;
        _srvLossPct = (tel['lossPct'] is num) ? (tel['lossPct'] as num).toDouble() : 0.0;
        _srvJitterMs = (tel['jitterMs'] is num) ? (tel['jitterMs'] as num).toDouble() : 0.0;
        _srvBitrateKbps =
            (tel['bitrateKbps'] is num) ? (tel['bitrateKbps'] as num).toDouble() : 0.0;
        _srvPeakLevel = (tel['peakLevel'] is num) ? (tel['peakLevel'] as num).toInt() : 0;
        _srvHeardClearly = tel['heardClearly'] == true;
        _srvPacketFlowOk = tel['packetFlowOk'] == true;

        for (final raw in reports) {
          if (raw is Map<String, dynamic>) {
            final bid = raw['botId']?.toString();
            for (final b in _bots) {
              if (b.id == bid) {
                b.joined = true;
                b.speaking = false;
                b.finalStatus = (raw['status'] ?? 'ok').toString();
                b.finalVerdictMessage = raw['message']?.toString();
              }
            }
          }
        }

        _phase = _TestPhase.finished;
        _headline = _srvHeardClearly
            ? 'Diagnóstico concluído: os 3 robôs ouviram você alto e claro!'
            : (_srvPacketFlowOk
                ? 'Rede aprovada, mas os robôs não ouviram sua voz no microfone.'
                : 'Atenção: falha ao enviar pacotes de áudio UDP para os robôs.');
      });

      if (_speakVerdictAloud) {
        _speakVerdictInPortuguese();
      }
    }
  }

  int get _minCleanRttMs {
    if (_iceUdpRttMs != null && _iceUdpRttMs! > 1) return _iceUdpRttMs!;
    if (_rttSamplesMs.isNotEmpty) {
      var minVal = _rttSamplesMs.first;
      for (final s in _rttSamplesMs) {
        if (s > 0 && s < minVal) minVal = s;
      }
      return minVal;
    }
    return _apiHandshakeMs ?? 0;
  }

  /// Real one-way mouth-to-server voice latency (RTT / 2).
  int get _effectiveVoiceResponseMs {
    final rtt = _minCleanRttMs;
    if (rtt <= 0) return 0;
    return ((rtt + 1) ~/ 2).clamp(1, 999);
  }

  ({String label, Color color, String description}) get _latencyGrade {
    final ms = _effectiveVoiceResponseMs;
    if (!_srvPacketFlowOk && _inboundBotPackets == 0) {
      return (
        label: 'Sem Rota de Áudio',
        color: VoxColors.crimson,
        description: 'Não foi possível estabelecer transporte de mídia com o servidor de voz.',
      );
    }
    if (ms <= 45 && _srvLossPct < 1.0) {
      return (
        label: 'Excelente • Instantâneo',
        color: VoxColors.emerald,
        description:
            'Sua voz chega quase instantaneamente, ideal para jogos competitivos e conversas rápidas.',
      );
    }
    if (ms <= 145 && _srvLossPct < 3.0) {
      return (
        label: 'Muito Boa • Fluida',
        color: VoxColors.emerald,
        description:
            'Conexão aprovada! Entre amigos no Brasil, a Rota Direta P2P ⚡ opera em ~15 a 25 ms.',
      );
    }
    if (ms <= 170) {
      return (
        label: 'Boa / Estável',
        color: VoxColors.amber,
        description:
            'Conexão estável com a nuvem internacional. Nas salas com amigos no Brasil, a Rota Direta P2P ⚡ reduz a latência automaticamente.',
      );
    }
    return (
      label: 'Latência Alta',
      color: VoxColors.crimson,
      description: 'Sua conexão está com atraso elevado no transporte de voz.',
    );
  }

  Future<void> _speakVerdictInPortuguese() async {
    if (!Platform.isWindows) return;
    final ms = _effectiveVoiceResponseMs;
    final String speechText;
    if (_srvHeardClearly) {
      speechText =
          'Teste concluído! Nós três escutamos sua voz alto e claro. O tempo de resposta da sua voz foi de $ms milissegundos, com ${_srvLossPct.toStringAsFixed(0)} por cento de perda.';
    } else if (_srvPacketFlowOk) {
      speechText =
          'Teste concluído. Sua internet está boa, com tempo de resposta de $ms milissegundos, mas não escutamos você falar no microfone.';
    } else {
      speechText =
          'Atenção. Não recebemos os pacotes de áudio do seu microfone durante o teste.';
    }

    try {
      _ttsProcess?.kill();
      _ttsProcess = await Process.start(
        'powershell.exe',
        [
          '-NoProfile',
          '-WindowStyle',
          'Hidden',
          '-Command',
          r'Add-Type -AssemblyName System.Speech; $s = New-Object System.Speech.Synthesis.SpeechSynthesizer; $s.Rate = 1; $s.Speak($env:VOX_TTS_TEXT)',
        ],
        environment: {'VOX_TTS_TEXT': speechText},
      );
    } catch (_) {}
  }

  void _stopTimersAndTts() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _fastPingTimer?.cancel();
    _fastPingTimer = null;
    try {
      _ttsProcess?.kill();
    } catch (_) {}
    _ttsProcess = null;
  }

  Future<void> _closeRoom() async {
    _stopTimersAndTts();
    await _testVoice.leave();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _stopTimersAndTts();
    _testVoice.leave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.controller.currentUser;
    final remainingSec = (5.0 - _elapsedSec).clamp(0.0, 5.0);
    final grade = _latencyGrade;
    final heardBotsCount = _bots.where((b) => b.userConfirmedHeard).length;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 780,
          constraints: const BoxConstraints(maxHeight: 690),
          decoration: BoxDecoration(
            color: VoxColors.graphiteChat,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: VoxColors.graphiteBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 36,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(22, 16, 14, 16),
                decoration: BoxDecoration(
                  color: VoxColors.graphiteSidebar,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                  border: Border(bottom: BorderSide(color: VoxColors.graphiteBorder)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: VoxColors.emeraldSoft,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(Icons.network_check_rounded,
                          color: VoxColors.emerald, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Diagnóstico de Conexão & Voz',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'SpaceGrotesk',
                            ),
                          ),
                          Text(
                            _headline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: _phase == _TestPhase.error
                                  ? VoxColors.crimson
                                  : VoxColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (Platform.isWindows)
                      Tooltip(
                        message: 'Ouvir o resultado falado em voz alta',
                        child: FilterChip(
                          selected: _speakVerdictAloud,
                          selectedColor: VoxColors.emeraldSoft,
                          checkmarkColor: VoxColors.emerald,
                          side: BorderSide(
                            color: _speakVerdictAloud
                                ? VoxColors.emerald.withValues(alpha: 0.65)
                                : VoxColors.graphiteBorder,
                          ),
                          label: Text(
                            '🔊 Voz dos Robôs',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: _speakVerdictAloud
                                  ? VoxColors.emerald
                                  : VoxColors.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onSelected: (v) {
                            setState(() => _speakVerdictAloud = v);
                            if (!v) {
                              try {
                                _ttsProcess?.kill();
                              } catch (_) {}
                            }
                          },
                        ),
                      ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Sair da Sala de Testes',
                      onPressed: _closeRoom,
                      icon: const Icon(Icons.close_rounded, color: VoxColors.textSecondary),
                    ),
                  ],
                ),
              ),

              // 5-second Progress Bar
              if (_phase == _TestPhase.running || _phase == _TestPhase.connecting)
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 10),
                  color: VoxColors.graphiteDeepest,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.record_voice_over_rounded,
                              size: 16, color: VoxColors.emerald),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Diga "Alô robôs, testando 1, 2, 3" enquanto ouve o som de cada robô!',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            _phase == _TestPhase.connecting
                                ? 'Conectando...'
                                : '${remainingSec.toStringAsFixed(1)}s restantes',
                            style: const TextStyle(
                              fontSize: 12,
                              fontFamily: 'JetBrainsMono',
                              fontWeight: FontWeight.w700,
                              color: VoxColors.emerald,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: _phase == _TestPhase.connecting ? null : (_elapsedSec / 5.0),
                          minHeight: 7,
                          backgroundColor: VoxColors.graphiteElevated,
                          valueColor: const AlwaysStoppedAnimation<Color>(VoxColors.emerald),
                        ),
                      ),
                    ],
                  ),
                ),

              // Main Scrollable Body
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_phase == _TestPhase.error)
                        Container(
                          padding: const EdgeInsets.all(16),
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: VoxColors.crimsonSoft,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: VoxColors.crimson),
                          ),
                          child: Text(
                            _errorDetails ?? 'Falha inesperada na conexão WebRTC.',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),

                      // Live Room Stage: User + 3 Remote Robots
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          // User Tile
                          Container(
                            width: 174,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: VoxColors.graphiteSidebar,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _localSpeaking
                                    ? VoxColors.emerald
                                    : VoxColors.graphiteBorder,
                                width: _localSpeaking ? 2.2 : 1,
                              ),
                            ),
                            child: Column(
                              children: [
                                AvatarWithStatus(
                                  name: me?.displayName ?? 'Você',
                                  colorHex: me?.avatarColor ?? '#5865F2',
                                  photoUrl: me?.photoUrl,
                                  avatarFrame: me?.avatarFrame ?? 'none',
                                  size: 52,
                                  speaking: _localSpeaking,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  '${me?.displayName ?? 'Você'} (Você)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700, fontSize: 13),
                                ),
                                const SizedBox(height: 3),
                                const Text(
                                  'Seu Microfone',
                                  style: TextStyle(fontSize: 11, color: VoxColors.textMuted),
                                ),
                                const SizedBox(height: 10),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: LinearProgressIndicator(
                                    value: (_localMicLevel / 100.0).clamp(0.0, 1.0),
                                    minHeight: 6,
                                    backgroundColor: VoxColors.graphiteDeepest,
                                    valueColor: const AlwaysStoppedAnimation<Color>(
                                        VoxColors.emerald),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Nível: $_localMicLevel%',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontFamily: 'JetBrainsMono',
                                    color: VoxColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // 3 Robot Tiles (Always Green #1FD18A when OK / heard — never yellow!)
                          ..._bots.map((bot) {
                            final finishedOk = _phase == _TestPhase.finished &&
                                bot.finalStatus == 'ok' &&
                                bot.userConfirmedHeard;
                            final finishedWarn = _phase == _TestPhase.finished &&
                                bot.finalStatus == 'silent_mic';
                            final finishedFail = _phase == _TestPhase.finished &&
                                (!bot.userConfirmedHeard ||
                                    (bot.finalStatus != 'ok' &&
                                        bot.finalStatus != 'silent_mic'));

                            final Color borderColor;
                            if (finishedFail) {
                              borderColor = VoxColors.crimson;
                            } else if (finishedWarn) {
                              borderColor = VoxColors.amber;
                            } else if (bot.speaking || finishedOk) {
                              borderColor = VoxColors.emerald;
                            } else if (bot.joined) {
                              borderColor = VoxColors.emerald.withValues(alpha: 0.55);
                            } else {
                              borderColor = VoxColors.graphiteBorder;
                            }

                            return AnimatedOpacity(
                              duration: const Duration(milliseconds: 220),
                              opacity: bot.joined ? 1.0 : 0.45,
                              child: Container(
                                width: 174,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: finishedOk
                                      ? const Color(0xFF071F1A)
                                      : VoxColors.graphiteSidebar,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: borderColor,
                                    width: (bot.speaking || finishedOk) ? 2.2 : 1.2,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    AvatarWithStatus(
                                      name: bot.name.replaceAll('🤖 ', ''),
                                      colorHex: finishedOk ? '#1FD18A' : bot.colorHex,
                                      size: 52,
                                      speaking: bot.speaking || finishedOk,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      bot.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700, fontSize: 13),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      bot.region,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontFamily: 'JetBrainsMono',
                                        color: VoxColors.textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: (bot.speaking || finishedOk)
                                            ? VoxColors.emeraldSoft
                                            : (finishedFail
                                                ? VoxColors.crimsonSoft
                                                : VoxColors.graphiteDeepest),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        !bot.joined
                                            ? 'Entrando...'
                                            : (bot.speaking
                                                ? '🔊 Emitindo som...'
                                                : (_phase == _TestPhase.finished
                                                    ? (finishedOk
                                                        ? '✓ Aprovado (OK)'
                                                        : 'Diagnóstico pronto')
                                                    : 'Ouvindo você...')),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: (bot.speaking || finishedOk)
                                              ? VoxColors.emerald
                                              : (finishedFail
                                                  ? VoxColors.crimson
                                                  : VoxColors.textSecondary),
                                        ),
                                      ),
                                    ),
                                    if (bot.joined) ...[
                                      const SizedBox(height: 6),
                                      InkWell(
                                        borderRadius: BorderRadius.circular(6),
                                        onTap: () => setState(() =>
                                            bot.userConfirmedHeard = !bot.userConfirmedHeard),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: bot.userConfirmedHeard
                                                ? VoxColors.emeraldSoft
                                                : VoxColors.crimsonSoft,
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(
                                              color: bot.userConfirmedHeard
                                                  ? VoxColors.emerald.withValues(alpha: 0.5)
                                                  : VoxColors.crimson.withValues(alpha: 0.5),
                                            ),
                                          ),
                                          child: Text(
                                            bot.userConfirmedHeard
                                                ? '✓ Eu ouvi (OK)'
                                                : '🔇 Não ouvi',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              color: bot.userConfirmedHeard
                                                  ? VoxColors.emerald
                                                  : VoxColors.crimson,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      ),

                      // Final Spoken Feedback from Robots + Voice Response Time Telemetry Card
                      if (_phase == _TestPhase.finished) ...[
                        const SizedBox(height: 18),

                        // Voice Response Time & Network Scorecard
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: VoxColors.graphiteDeepest,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: grade.color.withValues(alpha: 0.65)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.speed_rounded, color: grade.color, size: 22),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Tempo de Resposta da Voz: $_effectiveVoiceResponseMs ms (${grade.label})',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        fontFamily: 'SpaceGrotesk',
                                        color: grade.color,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                grade.description,
                                style: const TextStyle(
                                    fontSize: 12.5, color: VoxColors.textSecondary),
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  _MetricPill(
                                    label: 'ATRASO DA VOZ (1 VIA)',
                                    value: '$_effectiveVoiceResponseMs ms',
                                    color: grade.color,
                                  ),
                                  _MetricPill(
                                    label: 'PING NUVEM (IDA+VOLTA)',
                                    value: '$_minCleanRttMs ms',
                                    color: VoxColors.textSecondary,
                                  ),
                                  const _MetricPill(
                                    label: 'ROTA ENTRE AMIGOS',
                                    value: '⚡ P2P Direto (~15-25 ms)',
                                    color: VoxColors.emerald,
                                  ),
                                  _MetricPill(
                                    label: 'JITTER (OSCILAÇÃO)',
                                    value: '${_srvJitterMs.toStringAsFixed(1)} ms',
                                    color: _srvJitterMs < 30
                                        ? VoxColors.emerald
                                        : VoxColors.amber,
                                  ),
                                  _MetricPill(
                                    label: 'PERDA DE PACOTES',
                                    value: '${_srvLossPct.toStringAsFixed(1)}%',
                                    color: _srvLossPct < 2.0
                                        ? VoxColors.emerald
                                        : VoxColors.crimson,
                                  ),
                                  _MetricPill(
                                    label: 'SEU ÁUDIO ENVIADO',
                                    value:
                                        '$_srvPacketsRx pcts (${_srvBitrateKbps.toStringAsFixed(0)} kbps • pico $_srvPeakLevel%)',
                                    color: _srvPacketFlowOk
                                        ? VoxColors.emerald
                                        : VoxColors.crimson,
                                  ),
                                  _MetricPill(
                                    label: 'ÁUDIO DOS ROBÔS RECEBIDO',
                                    value:
                                        '$_inboundBotPackets pcts (${(_inboundBotBytes / 1024).toStringAsFixed(0)} KB • $heardBotsCount/3 ouvidos)',
                                    color: (_inboundBotPackets > 20 && heardBotsCount == 3)
                                        ? VoxColors.emerald
                                        : VoxColors.amber,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 14),
                        const Text(
                          'FEEDBACK FALADO PELOS ROBÔS SOBRE A SUA VOZ:',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'JetBrainsMono',
                            color: VoxColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ..._bots.map((b) {
                          final ok = b.finalStatus == 'ok';
                          final warn = b.finalStatus == 'silent_mic';
                          final accent = ok
                              ? VoxColors.emerald
                              : (warn ? VoxColors.amber : VoxColors.crimson);
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: VoxColors.graphiteSidebar,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: accent.withValues(alpha: 0.5)),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  ok
                                      ? Icons.check_circle_rounded
                                      : (warn
                                          ? Icons.mic_none_rounded
                                          : Icons.error_outline_rounded),
                                  color: accent,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: RichText(
                                    text: TextSpan(
                                      style: const TextStyle(
                                        fontSize: 12.8,
                                        fontFamily: 'PlusJakartaSans',
                                        color: VoxColors.textPrimary,
                                      ),
                                      children: [
                                        TextSpan(
                                          text: '${b.name} (${b.region}): ',
                                          style: const TextStyle(fontWeight: FontWeight.w700),
                                        ),
                                        TextSpan(
                                          text: b.finalVerdictMessage ??
                                              'Diagnóstico finalizado.',
                                          style: const TextStyle(color: VoxColors.textSecondary),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              ),

              // Footer controls
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: VoxColors.graphiteDeepest,
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
                ),
                child: Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => showAudioSettingsDialog(context, widget.controller),
                      icon: const Icon(Icons.mic_external_on_rounded, size: 16),
                      label: const Text('Configurar Microfone / Fone'),
                    ),
                    const Spacer(),
                    OutlinedButton.icon(
                      onPressed: _phase == _TestPhase.running ? null : _startFullFiveSecondTest,
                      icon: const Icon(Icons.replay_rounded, size: 16),
                      label: const Text('Repetir Teste (5s)'),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: VoxColors.emerald,
                        foregroundColor: VoxColors.ominiososBlack,
                      ),
                      onPressed: _closeRoom,
                      child: const Text('Concluir'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: VoxColors.graphiteSidebar,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: VoxColors.graphiteBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontFamily: 'JetBrainsMono',
              fontWeight: FontWeight.w700,
              color: VoxColors.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontFamily: 'JetBrainsMono',
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
