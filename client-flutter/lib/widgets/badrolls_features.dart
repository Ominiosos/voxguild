import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../core/config.dart';
import '../core/gif_studio.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../state/app_controller.dart';
import 'common_widgets.dart';
import 'ominiosos_branding.dart';

/// Picks any supported image or file attachment (PDF character sheet, ZIP, MP3, WAV, TXT, JSON, MD).
Future<({Uint8List bytes, String filename})?> pickAnyBadRollsAttachment() async {
  final picker = ImagePicker();
  // On mobile or standard picker, XFile picker handles images; on Windows we can also use PowerShell OpenFileDialog for PDFs/files!
  if (Platform.isWindows) {
    try {
      final res = await Process.run('powershell', [
        '-NoProfile',
        '-STA',
        '-Command',
        r'''
Add-Type -AssemblyName System.Windows.Forms
$dlg = New-Object System.Windows.Forms.OpenFileDialog
$dlg.Title = "Anexar Imagem, Ficha PDF ou Arquivo Seguro - BadRolls"
$dlg.Filter = "Todos Suportados|*.png;*.jpg;*.jpeg;*.gif;*.webp;*.pdf;*.zip;*.mp3;*.wav;*.txt;*.md;*.json|Imagens & GIFs|*.png;*.jpg;*.jpeg;*.gif;*.webp|Fichas & Documentos|*.pdf;*.txt;*.md;*.json;*.zip|Áudios|*.mp3;*.wav"
if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
  Write-Output $dlg.FileName
}
'''
      ]);
      final path = res.stdout.toString().trim();
      if (path.isNotEmpty) {
        final f = File(path);
        if (await f.exists()) {
          final bytes = await f.readAsBytes();
          final name = path.split(Platform.pathSeparator).last;
          return (bytes: bytes, filename: name);
        }
      }
      return null;
    } catch (_) {}
  }

  final picked = await picker.pickImage(source: ImageSource.gallery);
  if (picked == null) return null;
  return (bytes: await picked.readAsBytes(), filename: picked.name);
}

/// Renders a server-verified cryptographic BadRolls RPG Dice Roll, Vampire 5e Pool, or Ominiosos 22-Entity Oracle!
class DiceRollMessageCard extends StatelessWidget {
  const DiceRollMessageCard({super.key, required this.roll});
  final DiceRollData roll;

  @override
  Widget build(BuildContext context) {
    final isCrit = roll.isCrit;
    final isFumble = roll.isFumble;
    final borderColor = isCrit
        ? VoxColors.ominiososGold
        : (isFumble ? VoxColors.crimson : VoxColors.libertyPurple.withValues(alpha: 0.75));
    final headerColor = isCrit
        ? VoxColors.ominiososGold
        : (isFumble ? VoxColors.crimson : const Color(0xFFD8B4FE));

    return Container(
      margin: const EdgeInsets.only(top: 6),
      constraints: const BoxConstraints(maxWidth: 460),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: VoxColors.graphiteDeepest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: (isCrit || isFumble) ? 1.5 : 1.0),
        boxShadow: isCrit
            ? [
                BoxShadow(
                  color: VoxColors.ominiososGold.withValues(alpha: 0.16),
                  blurRadius: 16,
                ),
              ]
            : (isFumble
                ? [
                    BoxShadow(
                      color: VoxColors.crimson.withValues(alpha: 0.18),
                      blurRadius: 16,
                    ),
                  ]
                : null),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                roll.mode == 'omen'
                    ? Icons.visibility_rounded
                    : (roll.mode == 'vtm' ? Icons.water_drop_rounded : Icons.casino_rounded),
                size: 16,
                color: headerColor,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '${roll.outcome} • ${roll.formula}',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: headerColor,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isCrit
                      ? VoxColors.ominiososGold
                      : (isFumble ? VoxColors.crimson : VoxColors.graphiteElevated),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  roll.mode == 'vtm'
                      ? '${roll.total} Sucesso${roll.total == 1 ? '' : 's'}'
                      : (roll.mode == 'omen' ? 'Arcano #${roll.total}' : '${roll.total}'),
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: isCrit
                        ? VoxColors.ominiososBlack
                        : (isFumble ? Colors.white : VoxColors.ominiososCream),
                  ),
                ),
              ),
            ],
          ),
          if (roll.entityName != null && roll.entityName!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              roll.entityName!,
              style: const TextStyle(
                fontFamily: 'Raleway',
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: VoxColors.ominiososGold,
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ...roll.rolls.map(
                  (val) => _DieChip(
                    value: val,
                    sides: roll.sides,
                    isHunger: false,
                    isVtm: roll.mode == 'vtm',
                  ),
                ),
                ...roll.hungerRolls.map(
                  (val) => _DieChip(
                    value: val,
                    sides: 10,
                    isHunger: true,
                    isVtm: true,
                  ),
                ),
                if (roll.modifier != 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: VoxColors.graphiteSidebar,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: VoxColors.graphiteBorder),
                    ),
                    child: Text(
                      roll.modifier > 0 ? '+${roll.modifier}' : '${roll.modifier}',
                      style: const TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: VoxColors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (roll.omenQuote.isNotEmpty) ...[
            const SizedBox(height: 9),
            Text(
              roll.omenQuote,
              style: const TextStyle(
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
                color: VoxColors.textSecondary,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DieChip extends StatelessWidget {
  const _DieChip({
    required this.value,
    required this.sides,
    required this.isHunger,
    required this.isVtm,
  });

  final int value;
  final int sides;
  final bool isHunger;
  final bool isVtm;

  @override
  Widget build(BuildContext context) {
    final isMax = value == sides;
    final isOne = value == 1;
    final isVtmHit = isVtm && value >= 6;

    Color bg = VoxColors.graphiteElevated;
    Color border = VoxColors.graphiteBorder;
    Color fg = VoxColors.ominiososCream;
    String suffix = '';

    if (isHunger) {
      bg = const Color(0xFF340B12);
      border = VoxColors.crimson.withValues(alpha: 0.75);
      fg = const Color(0xFFFFB4BE);
      if (value == 10) {
        suffix = ' 🩸';
        border = VoxColors.ominiososGold;
      } else if (value == 1) {
        suffix = ' 💀';
      }
    } else if (isMax) {
      bg = VoxColors.ominiososGold.withValues(alpha: 0.2);
      border = VoxColors.ominiososGold;
      fg = VoxColors.ominiososGold;
    } else if (isOne && (sides == 20 || isVtm)) {
      bg = VoxColors.crimsonSoft;
      border = VoxColors.crimson;
      fg = VoxColors.crimson;
    } else if (isVtmHit) {
      border = VoxColors.emerald.withValues(alpha: 0.7);
      fg = VoxColors.emerald;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border),
      ),
      child: Text(
        '$value$suffix',
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }
}

/// Interactive Dice Tray Dialog ("Bandeja Ritual de Dados BadRolls").
Future<void> showBadRollsDiceTrayDialog(
  BuildContext context,
  AppController controller, {
  bool forVoiceSideChat = false,
  bool forThread = false,
}) async {
  int tab = 0; // 0 = RPG Clássico (d20/d6/etc), 1 = Vampiro: A Máscara (Fome V5), 2 = Oráculo Ominiosos
  int diceCount = 1;
  int diceSides = 20;
  int modifier = 0;
  String keepMode = ''; // '', 'kh1', 'kl1'
  int vtmPool = 6;
  int vtmHunger = 2;
  int vtmDiff = 2;
  final labelCtrl = TextEditingController();

  Future<void> dispatchRoll(BuildContext ctx, String formula, String label) async {
    Navigator.pop(ctx);
    if (forThread) {
      await controller.sendThreadReply(label, rollFormula: formula);
    } else if (forVoiceSideChat) {
      await controller.sendVoiceChatMessage(label, rollFormula: formula);
    } else {
      await controller.sendMessage(label, rollFormula: formula);
    }
  }

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final modPart = modifier > 0 ? '+$modifier' : (modifier < 0 ? '$modifier' : '');
        final effectiveCount = keepMode.isNotEmpty && diceCount < 2 ? 2 : diceCount;
        final builtStandard = '${effectiveCount}d$diceSides$keepMode$modPart';

        return AlertDialog(
          backgroundColor: VoxColors.graphiteSidebar,
          title: Row(
            children: [
              const Icon(Icons.casino_rounded, color: VoxColors.ominiososGold, size: 22),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Bandeja Ritual BadRolls',
                  style: TextStyle(fontFamily: 'Raleway', fontWeight: FontWeight.w800, fontSize: 18),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 450,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 0, label: Text('Poliédricos')),
                      ButtonSegment(value: 1, label: Text('Vampiro V5')),
                      ButtonSegment(value: 2, label: Text('Oráculo 22')),
                    ],
                    selected: {tab},
                    onSelectionChanged: (s) => setState(() => tab = s.first),
                  ),
                  const SizedBox(height: 16),

                  if (tab == 0) ...[
                    const Text(
                      'ESCOLHA O DADO',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: VoxColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [4, 6, 8, 10, 12, 20, 100].map((s) {
                        final sel = diceSides == s;
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setState(() => diceSides = s),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                            decoration: BoxDecoration(
                              color: sel ? VoxColors.ominiososGold : VoxColors.graphiteDeepest,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: sel ? VoxColors.ominiososGold : VoxColors.graphiteBorder,
                              ),
                            ),
                            child: Text(
                              'd$s',
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: sel ? VoxColors.ominiososBlack : VoxColors.textPrimary,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _StepperBox(
                            label: 'Qtd. Dados',
                            value: '$effectiveCount',
                            onMinus: () => setState(() => diceCount = (diceCount - 1).clamp(1, 20)),
                            onPlus: () => setState(() => diceCount = (diceCount + 1).clamp(1, 20)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StepperBox(
                            label: 'Modificador',
                            value: modifier >= 0 ? '+$modifier' : '$modifier',
                            onMinus: () => setState(() => modifier = (modifier - 1).clamp(-20, 30)),
                            onPlus: () => setState(() => modifier = (modifier + 1).clamp(-20, 30)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Normal'),
                          selected: keepMode == '',
                          onSelected: (_) => setState(() => keepMode = ''),
                        ),
                        ChoiceChip(
                          label: const Text('Vantagem (2d20kh1)'),
                          selected: keepMode == 'kh1',
                          onSelected: (_) => setState(() {
                            keepMode = 'kh1';
                            if (diceCount < 2) diceCount = 2;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('Desvantagem (2d20kl1)'),
                          selected: keepMode == 'kl1',
                          onSelected: (_) => setState(() {
                            keepMode = 'kl1';
                            if (diceCount < 2) diceCount = 2;
                          }),
                        ),
                      ],
                    ),
                  ] else if (tab == 1) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: VoxColors.graphiteDeepest,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: VoxColors.crimson.withValues(alpha: 0.45)),
                      ),
                      child: const Text(
                        'Parada de Vampiro: A Máscara (d10): sucessos em 6+, pares de 10 geram Crítico (+4 sucessos). Se um 10 cair no Dado de Fome, ocorre Crítico Bestial; se falhar com 1 na Fome, ocorre Falha Bestial.',
                        style: TextStyle(fontSize: 12, color: VoxColors.textSecondary, height: 1.4),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _StepperBox(
                            label: 'Parada Total',
                            value: '${vtmPool}d10',
                            onMinus: () => setState(() => vtmPool = (vtmPool - 1).clamp(1, 20)),
                            onPlus: () => setState(() => vtmPool = (vtmPool + 1).clamp(1, 20)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _StepperBox(
                            label: 'Fome 🩸',
                            value: '$vtmHunger',
                            onMinus: () => setState(() => vtmHunger = (vtmHunger - 1).clamp(0, 5)),
                            onPlus: () => setState(() => vtmHunger = (vtmHunger + 1).clamp(0, 5)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _StepperBox(
                            label: 'Dificuldade',
                            value: '$vtmDiff',
                            onMinus: () => setState(() => vtmDiff = (vtmDiff - 1).clamp(1, 10)),
                            onPlus: () => setState(() => vtmDiff = (vtmDiff + 1).clamp(1, 10)),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: VoxColors.graphiteDeepest,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: VoxColors.ominiososGold.withValues(alpha: 0.45)),
                      ),
                      child: const Text(
                        'Invoca criptograficamente uma das 22 Entidades Maiores da Ominiosos (direta ou invertida) para responder à sua pergunta ou decidir o destino da cena.',
                        style: TextStyle(fontSize: 12.5, color: VoxColors.textSecondary, height: 1.45),
                      ),
                    ),
                  ],

                  const SizedBox(height: 14),
                  TextField(
                    controller: labelCtrl,
                    decoration: InputDecoration(
                      labelText: tab == 2 ? 'Pergunta ao Oráculo (opcional)' : 'Perícia ou motivo (opcional)',
                      hintText: tab == 1
                          ? 'Ex.: Persuasão no Elysium'
                          : (tab == 2 ? 'Ex.: Devemos abrir o sarcófago?' : 'Ex.: Teste de Iniciativa'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Dica: no chat você também pode digitar /roll 1d20+5, /vtm 6 2 ou /omen direto.',
                    style: TextStyle(fontSize: 11, color: VoxColors.textMuted),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton.icon(
              icon: const Icon(Icons.casino_rounded, size: 17),
              label: Text(
                tab == 0
                    ? 'Rolar $builtStandard'
                    : (tab == 1 ? 'Rolar Sangue (${vtmPool}d10)' : 'Revelar Presságio'),
              ),
              onPressed: () {
                final reason = labelCtrl.text.trim();
                if (tab == 0) {
                  dispatchRoll(ctx, builtStandard, reason);
                } else if (tab == 1) {
                  dispatchRoll(ctx, 'vtm:$vtmPool $vtmHunger $vtmDiff', reason);
                } else {
                  dispatchRoll(ctx, 'omen', reason);
                }
              },
            ),
          ],
        );
      },
    ),
  );
}

class _StepperBox extends StatelessWidget {
  const _StepperBox({
    required this.label,
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });

  final String label;
  final String value;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: VoxColors.graphiteDeepest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: VoxColors.graphiteBorder),
      ),
      child: Column(
        children: [
          Text(label, style: const TextStyle(fontSize: 10.5, color: VoxColors.textMuted)),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              InkWell(
                onTap: onMinus,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.remove_rounded, size: 16, color: VoxColors.textSecondary),
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              InkWell(
                onTap: onPlus,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.add_rounded, size: 16, color: VoxColors.ominiososGold),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Interactive Poll Widget ("Plebiscito do Culto").
class PollMessageCard extends StatelessWidget {
  const PollMessageCard({
    super.key,
    required this.poll,
    required this.currentUserId,
    required this.onVote,
  });

  final PollData poll;
  final String? currentUserId;
  final void Function(String optionId) onVote;

  @override
  Widget build(BuildContext context) {
    final total = poll.totalVotes;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      constraints: const BoxConstraints(maxWidth: 440),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: VoxColors.graphiteDeepest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: VoxColors.graphiteBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.how_to_vote_rounded, size: 16, color: VoxColors.ominiososGold),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  poll.question,
                  style: const TextStyle(
                    fontFamily: 'Raleway',
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: VoxColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...poll.options.map((opt) {
            final voted = currentUserId != null && opt.votes.contains(currentUserId);
            final pct = total > 0 ? (opt.votes.length / total) : 0.0;
            final pctLabel = '${(pct * 100).round()}%';

            return Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onVote(opt.id),
                child: Container(
                  decoration: BoxDecoration(
                    color: VoxColors.graphiteSidebar,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: voted ? VoxColors.ominiososGold : VoxColors.graphiteBorder,
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: pct.clamp(0.0, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: voted
                                  ? VoxColors.ominiososGold.withValues(alpha: 0.22)
                                  : VoxColors.princessBlue.withValues(alpha: 0.20),
                              borderRadius: BorderRadius.circular(7),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                        child: Row(
                          children: [
                            Icon(
                              voted
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 16,
                              color: voted ? VoxColors.ominiososGold : VoxColors.textMuted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                opt.label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: voted ? FontWeight.w700 : FontWeight.w500,
                                  color: VoxColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${opt.votes.length} • $pctLabel',
                              style: const TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 11,
                                color: VoxColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 2),
          Text(
            '$total voto${total == 1 ? '' : 's'} registrado${total == 1 ? '' : 's'} • ${poll.multiSelect ? 'Múltipla escolha' : 'Voto único'}',
            style: const TextStyle(fontSize: 11, color: VoxColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Dialog to create an interactive Poll ("Criar Plebiscito do Culto").
Future<void> showCreatePollDialog(
  BuildContext context,
  AppController controller, {
  bool forVoiceSideChat = false,
}) async {
  final questionCtrl = TextEditingController();
  final optionCtrls = <TextEditingController>[
    TextEditingController(),
    TextEditingController(),
  ];
  bool multiSelect = false;

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        backgroundColor: VoxColors.graphiteSidebar,
        title: const Text('Criar Enquete / Plebiscito'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: questionCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Pergunta do Plebiscito',
                    hintText: 'Ex.: Qual campanha jogaremos nesta sexta à meia-noite?',
                  ),
                ),
                const SizedBox(height: 14),
                ...List.generate(optionCtrls.length, (idx) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: optionCtrls[idx],
                            decoration: InputDecoration(
                              labelText: 'Opção ${idx + 1}',
                            ),
                          ),
                        ),
                        if (optionCtrls.length > 2)
                          IconButton(
                            onPressed: () => setState(() => optionCtrls.removeAt(idx)),
                            icon: const Icon(Icons.close_rounded, size: 18, color: VoxColors.textMuted),
                          ),
                      ],
                    ),
                  );
                }),
                if (optionCtrls.length < 6)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() => optionCtrls.add(TextEditingController())),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Adicionar opção'),
                    ),
                  ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: multiSelect,
                  title: const Text('Permitir voto em múltiplas opções'),
                  onChanged: (v) => setState(() => multiSelect = v),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              final q = questionCtrl.text.trim();
              final opts = optionCtrls.map((c) => c.text.trim()).where((s) => s.isNotEmpty).toList();
              if (q.isEmpty || opts.length < 2) return;
              Navigator.pop(ctx);
              final pollPayload = {
                'question': q,
                'options': opts,
                'multiSelect': multiSelect,
              };
              if (forVoiceSideChat) {
                await controller.sendVoiceChatMessage('', poll: pollPayload);
              } else {
                await controller.sendMessage('', poll: pollPayload);
              }
            },
            child: const Text('Publicar Enquete'),
          ),
        ],
      ),
    ),
  );
}

/// Renders a non-image File Attachment (PDF character sheet, ZIP, audio, notes).
class FileAttachmentCard extends StatelessWidget {
  const FileAttachmentCard({
    super.key,
    required this.attachmentUrl,
    required this.attachmentName,
  });

  final String attachmentUrl;
  final String attachmentName;

  Future<void> _openExternally(BuildContext context, String url) async {
    try {
      if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', url]);
        return;
      }
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Link seguro do arquivo copiado para abrir no navegador.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = VoxConfig.resolveMediaUrl(attachmentUrl);
    final lower = attachmentName.toLowerCase();
    final IconData icon = lower.endsWith('.pdf')
        ? Icons.picture_as_pdf_rounded
        : (lower.endsWith('.mp3') || lower.endsWith('.wav'))
            ? Icons.audiotrack_rounded
            : lower.endsWith('.zip')
                ? Icons.folder_zip_rounded
                : Icons.description_rounded;

    return Container(
      margin: const EdgeInsets.only(top: 6),
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: VoxColors.graphiteDeepest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: VoxColors.graphiteBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: VoxColors.graphiteElevated,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: VoxColors.ominiososGold, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attachmentName.isNotEmpty ? attachmentName : 'Arquivo Anexado',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const Text(
                  'Anexo Criptografado BadRolls',
                  style: TextStyle(fontSize: 11, color: VoxColors.textMuted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Baixar / Abrir anexo',
            onPressed: () => _openExternally(context, url),
            icon: const Icon(Icons.download_rounded, color: VoxColors.ominiososGold, size: 20),
          ),
        ],
      ),
    );
  }
}

/// Pinned Messages Modal ("📌 Arquivos Fixados").
Future<void> showPinnedMessagesDialog(
  BuildContext context,
  AppController controller, {
  bool forVoiceSideChat = false,
}) async {
  await showDialog(
    context: context,
    builder: (ctx) => FutureBuilder<List<ChatMessage>>(
      future: controller.fetchCurrentPinnedMessages(forVoiceSideChat: forVoiceSideChat),
      builder: (ctx, snap) {
        final list = snap.data ?? const [];
        return AlertDialog(
          backgroundColor: VoxColors.graphiteSidebar,
          title: const Row(
            children: [
              Icon(Icons.push_pin_rounded, color: VoxColors.ominiososGold, size: 20),
              SizedBox(width: 8),
              Text('Mensagens Fixadas'),
            ],
          ),
          content: SizedBox(
            width: 460,
            height: 380,
            child: snap.connectionState == ConnectionState.waiting
                ? Center(child: CircularProgressIndicator(color: VoxColors.blurple))
                : list.isEmpty
                    ? const Center(
                        child: Text(
                          'Nenhuma mensagem fixada nesta câmara ainda. Passe o mouse sobre qualquer mensagem e clique no alfinete para fixar.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: VoxColors.textMuted, fontSize: 13),
                        ),
                      )
                    : ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final m = list[idx];
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: VoxColors.graphiteDeepest,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: VoxColors.graphiteBorder),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    AvatarWithStatus(
                                      name: m.authorName,
                                      colorHex: m.authorAvatarColor,
                                      photoUrl: m.authorPhotoUrl,
                                      avatarFrame: m.authorAvatarFrame,
                                      size: 26,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        m.authorName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Desafixar',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.close_rounded,
                                          size: 16, color: VoxColors.textMuted),
                                      onPressed: () async {
                                        await controller.togglePinMessage(
                                          m.id,
                                          inVoiceChat: forVoiceSideChat,
                                        );
                                        if (ctx.mounted) Navigator.pop(ctx);
                                      },
                                    ),
                                  ],
                                ),
                                if (m.content.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  BadRollsMarkdownText(text: m.content, fontSize: 13),
                                ],
                                if (m.rollData != null) DiceRollMessageCard(roll: m.rollData!),
                              ],
                            ),
                          );
                        },
                      ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar')),
          ],
        );
      },
    ),
  );
}

/// Global Server Message Search Modal ("🔍 Vasculhar Arquivos do Santuário").
Future<void> showServerSearchDialog(BuildContext context, AppController controller) async {
  final qCtrl = TextEditingController();
  List<ChatMessage> results = [];
  bool searching = false;
  final fmt = DateFormat('dd/MM HH:mm');

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        Future<void> runSearch() async {
          if (qCtrl.text.trim().length < 2) return;
          setState(() => searching = true);
          try {
            results = await controller.searchCurrentServerMessages(qCtrl.text);
          } finally {
            if (ctx.mounted) setState(() => searching = false);
          }
        }

        return AlertDialog(
          backgroundColor: VoxColors.graphiteSidebar,
          title: Text('Buscar em ${controller.selectedServer?.name ?? 'Santuário'}'),
          content: SizedBox(
            width: 500,
            height: 400,
            child: Column(
              children: [
                TextField(
                  controller: qCtrl,
                  autofocus: true,
                  onSubmitted: (_) => runSearch(),
                  decoration: InputDecoration(
                    hintText: 'Digite uma palavra, @iniciado ou pista...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_forward_rounded),
                      onPressed: runSearch,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: searching
                      ? Center(child: CircularProgressIndicator(color: VoxColors.blurple))
                      : results.isEmpty
                          ? const Center(
                              child: Text(
                                'Pesquise termos com 2+ letras para vasculhar todas as câmaras.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: VoxColors.textMuted, fontSize: 12.5),
                              ),
                            )
                          : ListView.separated(
                              itemCount: results.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (_, idx) {
                                final m = results[idx];
                                return InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () async {
                                    Navigator.pop(ctx);
                                    await controller.jumpToChannelById(m.channelId);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.all(11),
                                    decoration: BoxDecoration(
                                      color: VoxColors.graphiteDeepest,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: VoxColors.graphiteBorder),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: VoxColors.graphiteElevated,
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                '#${m.channelName ?? 'câmara'}',
                                                style: const TextStyle(
                                                  fontFamily: 'JetBrainsMono',
                                                  fontSize: 10.5,
                                                  color: VoxColors.ominiososGold,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                m.authorName,
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w700, fontSize: 12.5),
                                              ),
                                            ),
                                            if (m.createdAt != null)
                                              Text(
                                                fmt.format(m.createdAt!.toLocal()),
                                                style: const TextStyle(
                                                  fontFamily: 'JetBrainsMono',
                                                  fontSize: 10.5,
                                                  color: VoxColors.textMuted,
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          m.content,
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontSize: 13, color: VoxColors.textPrimary),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar')),
          ],
        );
      },
    ),
  );
}

/// Right-side Discord-style Thread Panel ("🧵 Tópico").
class ThreadDrawerPanel extends StatefulWidget {
  const ThreadDrawerPanel({super.key, required this.controller});
  final AppController controller;

  @override
  State<ThreadDrawerPanel> createState() => _ThreadDrawerPanelState();
}

class _ThreadDrawerPanelState extends State<ThreadDrawerPanel> {
  final _replyCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _replyCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || _replyCtrl.text.trim().isEmpty) return;
    setState(() => _sending = true);
    try {
      final parent = widget.controller.activeThreadParent;
      final customTitle = (parent?.threadTitle == null || parent!.threadTitle!.isEmpty)
          ? _titleCtrl.text.trim()
          : null;
      await widget.controller.sendThreadReply(
        _replyCtrl.text,
        threadTitle: customTitle,
      );
      _replyCtrl.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final parent = c.activeThreadParent;
    if (parent == null) return const SizedBox.shrink();
    final fmt = DateFormat('HH:mm');

    return Container(
      width: 356,
      decoration: BoxDecoration(
        color: VoxColors.graphiteSidebar,
        border: Border(left: BorderSide(color: VoxColors.graphiteBorder)),
      ),
      child: Column(
        children: [
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: VoxColors.graphiteDeepest)),
            ),
            child: Row(
              children: [
                const Icon(Icons.account_tree_outlined,
                    size: 18, color: VoxColors.ominiososGold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    (parent.threadTitle != null && parent.threadTitle!.isNotEmpty)
                        ? parent.threadTitle!
                        : 'Tópico de ${parent.authorName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
                IconButton(
                  tooltip: 'Fechar tópico',
                  visualDensity: VisualDensity.compact,
                  onPressed: c.closeThread,
                  icon: const Icon(Icons.close_rounded, size: 18, color: VoxColors.textSecondary),
                ),
              ],
            ),
          ),
          if (parent.threadTitle == null || parent.threadTitle!.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
              child: TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Título do tópico (opcional)',
                  hintText: 'Ex.: Investigação da Cripta',
                ),
              ),
            ),
          Expanded(
            child: c.loadingThread
                ? Center(child: CircularProgressIndicator(color: VoxColors.blurple))
                : ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      // Parent message card
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: VoxColors.graphiteDeepest,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: VoxColors.ominiososGold.withValues(alpha: 0.35)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                AvatarWithStatus(
                                  name: parent.authorName,
                                  colorHex: parent.authorAvatarColor,
                                  photoUrl: parent.authorPhotoUrl,
                                  avatarFrame: parent.authorAvatarFrame,
                                  size: 28,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    parent.authorName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700, fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                            if (parent.content.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              BadRollsMarkdownText(
                                text: parent.content,
                                fontSize: 13,
                                myHandle: c.currentUser?.handle,
                              ),
                            ],
                            if (parent.rollData != null)
                              DiceRollMessageCard(roll: parent.rollData!),
                          ],
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1),
                      ),
                      if (c.activeThreadMessages.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Text(
                            'Inicie a discussão paralela abaixo sem poluir o canal principal.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: VoxColors.textMuted, fontSize: 12),
                          ),
                        )
                      else
                        ...c.activeThreadMessages.map((m) {
                          final tStr = m.createdAt != null
                              ? fmt.format(m.createdAt!.toLocal())
                              : '';
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AvatarWithStatus(
                                  name: m.authorName,
                                  colorHex: m.authorAvatarColor,
                                  photoUrl: m.authorPhotoUrl,
                                  avatarFrame: m.authorAvatarFrame,
                                  size: 30,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            m.authorName,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700, fontSize: 12.5),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            tStr,
                                            style: const TextStyle(
                                              fontFamily: 'JetBrainsMono',
                                              fontSize: 10,
                                              color: VoxColors.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (m.content.isNotEmpty)
                                        BadRollsMarkdownText(
                                          text: m.content,
                                          fontSize: 13,
                                          myHandle: c.currentUser?.handle,
                                        ),
                                      if (m.rollData != null)
                                        DiceRollMessageCard(roll: m.rollData!),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: VoxColors.graphiteElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: VoxColors.graphiteBorder),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Rolar dados no tópico',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => showBadRollsDiceTrayDialog(
                      context,
                      c,
                      forThread: true,
                    ),
                    icon: const Icon(Icons.casino_outlined,
                        size: 18, color: VoxColors.ominiososGold),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _replyCtrl,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        filled: false,
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: 'Responder no tópico...',
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _sending ? null : _send,
                    icon: Icon(Icons.send_rounded, size: 18, color: VoxColors.blurple),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Per-User Volume & Profile Control Dialog in Voice Calls (`0%..200%`).
Future<void> showPeerVolumeDialog(
  BuildContext context,
  AppController controller,
  VoiceParticipant peer,
  VoidCallback onOpenFullProfile,
) async {
  final isMe = peer.userId == controller.currentUser?.id;
  if (isMe) {
    onOpenFullProfile();
    return;
  }
  double vol = controller.peerVolume(peer.userId);

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        backgroundColor: VoxColors.graphiteSidebar,
        title: Row(
          children: [
            AvatarWithStatus(
              name: peer.displayName,
              colorHex: peer.avatarColor,
              photoUrl: peer.photoUrl,
              avatarFrame: peer.avatarFrame,
              size: 36,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                peer.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'VOLUME INDIVIDUAL NA CALL',
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: VoxColors.textMuted,
                    ),
                  ),
                  Text(
                    '${(vol * 100).round()}%',
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: VoxColors.ominiososGold,
                    ),
                  ),
                ],
              ),
              Slider(
                value: vol,
                min: 0.0,
                max: 2.0,
                divisions: 40,
                activeColor: VoxColors.ominiososGold,
                onChanged: (v) {
                  setState(() => vol = v);
                  controller.setPeerVolume(peer.userId, v);
                },
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () {
                      setState(() => vol = 0.0);
                      controller.setPeerVolume(peer.userId, 0.0);
                    },
                    child: const Text('Silenciar (0%)'),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => vol = 1.0);
                      controller.setPeerVolume(peer.userId, 1.0);
                    },
                    child: const Text('Padrão (100%)'),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => vol = 2.0);
                      controller.setPeerVolume(peer.userId, 2.0);
                    },
                    child: const Text('Boost (200%)'),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              onOpenFullProfile();
            },
            icon: const Icon(Icons.person_outline_rounded, size: 16),
            label: const Text('Ver Ficha de Perfil'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Concluir'),
          ),
        ],
      ),
    ),
  );
}

/// Sanctuary / Server Settings Dialog (Edit Name, Description, Custom Icon, Banner, Leave or Dissolve).
Future<void> showServerSettingsDialog(BuildContext context, AppController c) async {
  final srv = c.selectedServer;
  if (srv == null) return;
  final canEdit = c.myMembership?.canManageChannels == true || srv.ownerId == c.currentUser?.id;
  final isOwner = srv.ownerId == c.currentUser?.id;

  final nameCtrl = TextEditingController(text: srv.name);
  final descCtrl = TextEditingController(text: srv.description ?? '');
  final initialsCtrl = TextEditingController(text: srv.iconInitials);
  String colorHex = srv.accentColor;
  String? uploadedIconUrl;
  String? uploadedBannerUrl;
  bool uploading = false;

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        backgroundColor: VoxColors.graphiteSidebar,
        title: Text('Configurações • ${srv.name}'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: VoxColors.graphiteDeepest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: VoxColors.graphiteBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.vpn_key_outlined,
                          size: 16, color: VoxColors.ominiososGold),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Código de Convite: ${c.isStreamerModeActive ? '••••••' : srv.inviteCode}',
                          style: const TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: srv.inviteCode));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Código de convite copiado!')),
                          );
                        },
                        child: const Text('Copiar'),
                      ),
                    ],
                  ),
                ),
                if (canEdit) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(labelText: 'Nome do Santuário'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: initialsCtrl,
                          maxLength: 3,
                          decoration: const InputDecoration(
                            labelText: 'Sigla',
                            counterText: '',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Descrição / Lema do Culto'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: uploading
                              ? null
                              : () async {
                                  final picked = await pickRawAnimatedOrStaticMedia();
                                  if (picked == null) return;
                                  setState(() => uploading = true);
                                  try {
                                    final up = await c.api
                                        .uploadMediaFile(picked.bytes, picked.filename);
                                    setState(() => uploadedIconUrl = up.filename);
                                  } finally {
                                    if (ctx.mounted) setState(() => uploading = false);
                                  }
                                },
                          icon: const Icon(Icons.shield_outlined, size: 16),
                          label: Text(uploadedIconUrl != null ? 'Ícone Pronto ✓' : 'Enviar Ícone'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: uploading
                              ? null
                              : () async {
                                  final picked = await pickRawAnimatedOrStaticMedia();
                                  if (picked == null) return;
                                  setState(() => uploading = true);
                                  try {
                                    final up = await c.api
                                        .uploadMediaFile(picked.bytes, picked.filename);
                                    setState(() => uploadedBannerUrl = up.filename);
                                  } finally {
                                    if (ctx.mounted) setState(() => uploading = false);
                                  }
                                },
                          icon: const Icon(Icons.panorama_outlined, size: 16),
                          label:
                              Text(uploadedBannerUrl != null ? 'Capa Pronta ✓' : 'Enviar Capa'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: VoxColors.rolePalette.map((hex) {
                      final sel = hex.toUpperCase() == colorHex.toUpperCase();
                      return InkWell(
                        onTap: () => setState(() => colorHex = hex),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: VoxColors.fromHex(hex),
                            shape: BoxShape.circle,
                            border: sel
                                ? Border.all(color: VoxColors.ominiososCream, width: 2.5)
                                : null,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
                const Divider(height: 28),
                if (!isOwner)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: VoxColors.crimson,
                      side: const BorderSide(color: VoxColors.crimson),
                    ),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await c.leaveCurrentServer();
                    },
                    icon: const Icon(Icons.exit_to_app_rounded, size: 17),
                    label: const Text('Abandonar este Santuário'),
                  )
                else
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: VoxColors.crimson,
                      side: const BorderSide(color: VoxColors.crimson),
                    ),
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: ctx,
                        builder: (dCtx) => AlertDialog(
                          title: const Text('Dissolver Santuário permanentemente?'),
                          content: Text(
                            'Todas as câmaras e arquivos de "${srv.name}" serão incinerados sem possibilidade de recurso ao RH Oculto.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dCtx, false),
                              child: const Text('Cancelar'),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: VoxColors.crimson,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => Navigator.pop(dCtx, true),
                              child: const Text('Dissolver Santuário'),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true && ctx.mounted) {
                        Navigator.pop(ctx);
                        await c.deleteCurrentServer();
                      }
                    },
                    icon: const Icon(Icons.delete_forever_rounded, size: 17),
                    label: const Text('Dissolver Santuário'),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar')),
          if (canEdit)
            ElevatedButton(
              onPressed: uploading
                  ? null
                  : () async {
                      await c.updateCurrentServer(
                        name: nameCtrl.text.trim(),
                        description: descCtrl.text.trim(),
                        iconInitials: initialsCtrl.text.trim(),
                        accentColor: colorHex,
                        iconUrl: uploadedIconUrl,
                        bannerUrl: uploadedBannerUrl,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
              child: const Text('Salvar Alterações'),
            ),
        ],
      ),
    ),
  );
}

/// Edit or Delete Channel Dialog (Name, Category, Topic, Slowmode).
Future<void> showEditChannelDialog(
  BuildContext context,
  AppController controller,
  Channel channel,
) async {
  final nameCtrl = TextEditingController(text: channel.name);
  final catCtrl = TextEditingController(text: channel.effectiveCategory);
  final topicCtrl = TextEditingController(text: channel.topic ?? '');

  await showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: VoxColors.graphiteSidebar,
      title: Text('Editar Câmara • ${channel.name}'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Nome da câmara'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: catCtrl,
              decoration: const InputDecoration(
                labelText: 'Categoria (Seção recolhível)',
                hintText: 'Ex.: CÂMARAS DE TEXTO ou CAMPANHA V5',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: topicCtrl,
              decoration: const InputDecoration(labelText: 'Tópico / Descrição'),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: VoxColors.crimson,
                side: const BorderSide(color: VoxColors.crimson),
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await controller.deleteChannelById(channel.id);
              },
              icon: const Icon(Icons.delete_outline_rounded, size: 17),
              label: const Text('Excluir Câmara'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        ElevatedButton(
          onPressed: () async {
            if (nameCtrl.text.trim().isEmpty) return;
            await controller.updateChannelDetails(
              channelId: channel.id,
              name: nameCtrl.text.trim(),
              category: catCtrl.text.trim(),
              topic: topicCtrl.text.trim(),
            );
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('Salvar'),
        ),
      ],
    ),
  );
}
