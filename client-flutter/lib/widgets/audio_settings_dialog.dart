import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../core/theme.dart';
import '../services/voice_service.dart';
import '../state/app_controller.dart';
import 'nettest_dialog.dart';

Future<void> showAudioSettingsDialog(BuildContext context, AppController controller) async {
  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fechar configurações de áudio',
    barrierColor: Colors.black.withValues(alpha: 0.68),
    transitionDuration: const Duration(milliseconds: 230),
    pageBuilder: (ctx, _, __) => _AudioSettingsDialog(controller: controller),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(scale: Tween<double>(begin: 0.88, end: 1.0).animate(curved), child: child),
      );
    },
  );
}

class _AudioSettingsDialog extends StatefulWidget {
  const _AudioSettingsDialog({required this.controller});
  final AppController controller;

  @override
  State<_AudioSettingsDialog> createState() => _AudioSettingsDialogState();
}

class _AudioSettingsDialogState extends State<_AudioSettingsDialog> {
  final LocalMicLoopbackTester _tester = LocalMicLoopbackTester();
  List<MediaDeviceInfo> _inputs = [];
  List<MediaDeviceInfo> _outputs = [];
  List<MediaDeviceInfo> _cameras = [];
  bool _loadingDevices = true;
  bool _testingMic = false;
  int _testLevel = 0;
  String? _testError;

  @override
  void initState() {
    super.initState();
    _loadDevices();
  }

  Future<void> _loadDevices() async {
    setState(() => _loadingDevices = true);
    final res = await widget.controller.voiceService.listMediaDevices();
    if (!mounted) return;
    setState(() {
      _inputs = res.inputs;
      _outputs = res.outputs;
      _cameras = res.cameras;
      _loadingDevices = false;
    });
  }

  Future<void> _toggleMicTest() async {
    if (_testingMic) {
      await _tester.stop();
      if (mounted) {
        setState(() {
          _testingMic = false;
          _testLevel = 0;
        });
      }
      return;
    }

    setState(() {
      _testError = null;
      _testingMic = true;
    });

    await _tester.start(
      voiceService: widget.controller.voiceService,
      onLevel: (lvl) {
        if (mounted) setState(() => _testLevel = lvl);
      },
      onError: (err) {
        if (mounted) {
          setState(() {
            _testingMic = false;
            _testLevel = 0;
            _testError = err;
          });
        }
      },
    );
  }

  Future<void> _restartTestIfRunning() async {
    if (!_testingMic) return;
    await _tester.stop();
    if (!mounted) return;
    await _tester.start(
      voiceService: widget.controller.voiceService,
      onLevel: (lvl) {
        if (mounted) setState(() => _testLevel = lvl);
      },
      onError: (err) {
        if (mounted) {
          setState(() {
            _testingMic = false;
            _testLevel = 0;
            _testError = err;
          });
        }
      },
    );
  }

  @override
  void dispose() {
    _tester.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vs = widget.controller.voiceService;
    final prefs = vs.prefs;

    final selectedIn = _inputs.any((d) => d.deviceId == prefs.inputDeviceId)
        ? prefs.inputDeviceId
        : '';
    final selectedOut = _outputs.any((d) => d.deviceId == prefs.outputDeviceId)
        ? prefs.outputDeviceId
        : '';
    final selectedCam = _cameras.any((d) => d.deviceId == prefs.videoDeviceId)
        ? prefs.videoDeviceId
        : '';

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 560,
          constraints: const BoxConstraints(maxHeight: 650),
          decoration: BoxDecoration(
            color: VoxColors.graphiteSidebar,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: VoxColors.graphiteBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.5),
                blurRadius: 32,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(22, 18, 14, 16),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: VoxColors.graphiteBorder)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: VoxColors.blurpleTint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.mic_external_on_rounded,
                          color: VoxColors.blurple, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Voz, Vídeo & Áudio',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'SpaceGrotesk',
                            ),
                          ),
                          Text(
                            'Escolha seu microfone, câmera, fone/caixa de som e teste o retorno da sua voz.',
                            style: TextStyle(fontSize: 12, color: VoxColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Recarregar dispositivos',
                      onPressed: _loadDevices,
                      icon: const Icon(Icons.refresh_rounded, color: VoxColors.textSecondary),
                    ),
                    IconButton(
                      tooltip: 'Fechar',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: VoxColors.textSecondary),
                    ),
                  ],
                ),
              ),

              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Input & Output selectors
                      const _FieldLabel('DISPOSITIVO DE ENTRADA (MICROFONE)'),
                      const SizedBox(height: 6),
                      _loadingDevices
                          ? const LinearProgressIndicator(minHeight: 3)
                          : DropdownButtonFormField<String>(
                              initialValue: selectedIn,
                              isExpanded: true,
                              dropdownColor: VoxColors.graphiteDeepest,
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('Padrão do Sistema (Windows)'),
                                ),
                                ..._inputs.map(
                                  (d) => DropdownMenuItem(
                                    value: d.deviceId,
                                    child: Text(
                                      d.label.isNotEmpty ? d.label : 'Microfone (${d.deviceId})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (val) async {
                                await vs.updateAudioPreferences(
                                  inputDeviceId: val,
                                  updateInput: true,
                                );
                                setState(() {});
                                await _restartTestIfRunning();
                              },
                            ),

                      const SizedBox(height: 16),
                      const _FieldLabel('DISPOSITIVO DE SAÍDA (FONE / ALTO-FALANTE)'),
                      const SizedBox(height: 6),
                      _loadingDevices
                          ? const SizedBox.shrink()
                          : DropdownButtonFormField<String>(
                              initialValue: selectedOut,
                              isExpanded: true,
                              dropdownColor: VoxColors.graphiteDeepest,
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('Padrão do Sistema (Windows)'),
                                ),
                                ..._outputs.map(
                                  (d) => DropdownMenuItem(
                                    value: d.deviceId,
                                    child: Text(
                                      d.label.isNotEmpty ? d.label : 'Saída (${d.deviceId})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (val) async {
                                await vs.updateAudioPreferences(
                                  outputDeviceId: val,
                                  updateOutput: true,
                                );
                                setState(() {});
                                await _restartTestIfRunning();
                              },
                            ),

                      const SizedBox(height: 16),
                      const _FieldLabel('DISPOSITIVO DE VÍDEO (CÂMERA / WEBCAM)'),
                      const SizedBox(height: 6),
                      _loadingDevices
                          ? const SizedBox.shrink()
                          : DropdownButtonFormField<String>(
                              initialValue: selectedCam,
                              isExpanded: true,
                              dropdownColor: VoxColors.graphiteDeepest,
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('Câmera Padrão do Sistema'),
                                ),
                                ..._cameras.map(
                                  (d) => DropdownMenuItem(
                                    value: d.deviceId,
                                    child: Text(
                                      d.label.isNotEmpty ? d.label : 'Câmera (${d.deviceId})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (val) async {
                                await vs.updateAudioPreferences(
                                  videoDeviceId: val,
                                  updateVideo: true,
                                );
                                setState(() {});
                              },
                            ),

                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Expanded(child: _FieldLabel('VOLUME DE SAÍDA')),
                          Text(
                            '${(prefs.outputVolume * 100).round()}%',
                            style: const TextStyle(
                              fontSize: 12,
                              fontFamily: 'JetBrainsMono',
                              color: VoxColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: prefs.outputVolume,
                        min: 0.0,
                        max: 1.0,
                        activeColor: VoxColors.blurple,
                        onChanged: (v) async {
                          await vs.updateAudioPreferences(outputVolume: v);
                          setState(() {});
                        },
                      ),

                      // Discord-style "Vamos Verificar" Mic Test Box
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: VoxColors.graphiteDeepest,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _testingMic ? VoxColors.emerald : VoxColors.graphiteBorder,
                            width: _testingMic ? 1.5 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'VAMOS VERIFICAR SEU MICROFONE',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'JetBrainsMono',
                                color: VoxColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Problemas no microfone? Clique em Testar e diga alguma coisa — vamos tocar sua voz de volta para você.',
                              style: TextStyle(fontSize: 12, color: VoxColors.textMuted),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor:
                                        _testingMic ? VoxColors.crimson : VoxColors.emerald,
                                  ),
                                  onPressed: _toggleMicTest,
                                  icon: Icon(
                                    _testingMic ? Icons.stop_rounded : Icons.mic_rounded,
                                    size: 18,
                                  ),
                                  label: Text(_testingMic ? 'Parar Teste' : 'Vamos Verificar'),
                                ),
                                const SizedBox(width: 14),
                                Expanded(child: _SegmentedVuBar(level: _testLevel)),
                              ],
                            ),
                            if (_testError != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                'Erro ao abrir microfone: $_testError',
                                style: const TextStyle(color: VoxColors.crimson, fontSize: 12),
                              ),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Expanded(
                            child: _FieldLabel('SENSIBILIDADE DE DETECÇÃO DE VOZ'),
                          ),
                          Text(
                            '${prefs.vadThreshold}%',
                            style: const TextStyle(
                              fontSize: 12,
                              fontFamily: 'JetBrainsMono',
                              color: VoxColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: prefs.vadThreshold.toDouble(),
                        min: 1,
                        max: 45,
                        divisions: 44,
                        activeColor: VoxColors.emerald,
                        onChanged: (v) async {
                          await vs.updateAudioPreferences(vadThreshold: v.round());
                          setState(() {});
                        },
                      ),

                      const Divider(height: 20),
                      const _FieldLabel('PROCESSAMENTO DE VOZ'),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Supressão de Ruído', style: TextStyle(fontSize: 14)),
                        subtitle: const Text('Filtra ruído de teclado e ventilador',
                            style: TextStyle(fontSize: 12, color: VoxColors.textMuted)),
                        value: prefs.noiseSuppression,
                        activeTrackColor: VoxColors.blurple,
                        onChanged: (v) async {
                          await vs.updateAudioPreferences(noiseSuppression: v);
                          setState(() {});
                        },
                      ),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Cancelamento de Eco', style: TextStyle(fontSize: 14)),
                        subtitle: const Text('Evita eco quando você usa caixas de som',
                            style: TextStyle(fontSize: 12, color: VoxColors.textMuted)),
                        value: prefs.echoCancellation,
                        activeTrackColor: VoxColors.blurple,
                        onChanged: (v) async {
                          await vs.updateAudioPreferences(echoCancellation: v);
                          setState(() {});
                        },
                      ),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Controle Automático de Ganho',
                            style: TextStyle(fontSize: 14)),
                        subtitle: const Text('Equilibra automaticamente o volume da sua voz',
                            style: TextStyle(fontSize: 12, color: VoxColors.textMuted)),
                        value: prefs.autoGainControl,
                        activeTrackColor: VoxColors.blurple,
                        onChanged: (v) async {
                          await vs.updateAudioPreferences(autoGainControl: v);
                          setState(() {});
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // Footer
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                decoration: BoxDecoration(
                  color: VoxColors.graphiteDeepest,
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        await _tester.stop();
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        showNetworkBotTestDialog(context, widget.controller);
                      },
                      icon: const Icon(Icons.smart_toy_outlined,
                          size: 16, color: VoxColors.emerald),
                      label: const Text('Testar Internet na Sala com Robôs (5s)'),
                    ),
                    const Spacer(),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Concluído'),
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

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        fontFamily: 'JetBrainsMono',
        color: VoxColors.textSecondary,
        letterSpacing: 0.4,
      ),
    );
  }
}

class _SegmentedVuBar extends StatelessWidget {
  const _SegmentedVuBar({required this.level});
  final int level; // 0..100

  @override
  Widget build(BuildContext context) {
    const segments = 24;
    final litCount = ((level.clamp(0, 100) / 100.0) * segments).round();

    return SizedBox(
      height: 18,
      child: Row(
        children: List.generate(segments, (i) {
          final active = i < litCount;
          final Color activeColor = i < 16
              ? VoxColors.emerald
              : i < 21
                  ? VoxColors.amber
                  : VoxColors.crimson;
          return Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 70),
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: active ? activeColor : VoxColors.graphiteElevated,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          );
        }),
      ),
    );
  }
}
