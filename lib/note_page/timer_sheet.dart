import 'package:flutter/material.dart';
import 'timer_service.dart';

/// A modal bottom sheet countdown/stopwatch timer backed by [TimerService].
class TimerSheet extends StatelessWidget {
  const TimerSheet({super.key});

  String _formatTime(int totalSeconds) {
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = totalSeconds % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final timer = TimerService.instance;

    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final isCountdown = timer.mode == TimerMode.countdown;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── mode toggle ──
                SegmentedButton<TimerMode>(
                  segments: const [
                    ButtonSegment(
                      value: TimerMode.countdown,
                      label: Text('Nedräkning'),
                      icon: Icon(Icons.hourglass_bottom_outlined, size: 16),
                    ),
                    ButtonSegment(
                      value: TimerMode.stopwatch,
                      label: Text('Stoppur'),
                      icon: Icon(Icons.timer_outlined, size: 16),
                    ),
                  ],
                  selected: {timer.mode},
                  onSelectionChanged: (s) => timer.switchMode(s.first),
                ),
                const SizedBox(height: 16),

                // ── preset chips (countdown only) — always reserve space to avoid jumps ──
                Visibility(
                  visible: isCountdown && !timer.running,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final preset in const [
                        (1, '1 min'),
                        (2, '2 min'),
                        (5, '5 min')
                      ])
                        ActionChip(
                          label: Text(preset.$2),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => timer.setPreset(preset.$1),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── countdown display circle with start/pause inside ──
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: timer.running ? timer.pause : timer.start,
                  child: Semantics(
                    button: true,
                    label: timer.running ? 'Pause timer' : 'Start timer',
                    child: SizedBox(
                      width: 210,
                      height: 210,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (timer.progress != null)
                            SizedBox.expand(
                              child: CircularProgressIndicator(
                                value: timer.progress,
                                strokeWidth: 6,
                                backgroundColor: cs.surfaceContainerHighest,
                                color: timer.finished ? cs.error : cs.primary,
                              ),
                            ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _formatTime(timer.remainingSeconds),
                                style: TextStyle(
                                  fontSize: 44,
                                  fontWeight: FontWeight.w200,
                                  color:
                                      timer.finished ? cs.error : cs.onSurface,
                                  letterSpacing: 2,
                                ),
                              ),
                              if (timer.finished)
                                Text(
                                  'Klar!',
                                  style: TextStyle(
                                    color: cs.error,
                                    fontWeight: FontWeight.w600,
                                  ),
                                )
                              else
                                Icon(
                                  timer.running
                                      ? Icons.pause_circle_outline
                                      : Icons.play_circle_outline,
                                  size: 32,
                                  color: cs.primary,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // ── set time (countdown only, only when stopped) — always reserve space ──
                Visibility(
                  visible: isCountdown && !timer.running,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: _SetTimeRow(
                      minutes: timer.setMinutes,
                      seconds: timer.setSeconds,
                      onChanged: (m, s) => timer.setTime(m, s),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // ── reset at the bottom ──
                OutlinedButton.icon(
                  onPressed: timer.reset,
                  icon: const Icon(Icons.replay, size: 18),
                  label: const Text('Återställ'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A compact row of +/− steppers for setting minutes and seconds.
class _SetTimeRow extends StatelessWidget {
  const _SetTimeRow({
    required this.minutes,
    required this.seconds,
    required this.onChanged,
  });

  final int minutes;
  final int seconds;
  final void Function(int minutes, int seconds) onChanged;

  void _editMinutes(BuildContext context) {
    showDialog<int>(
      context: context,
      builder: (ctx) => _MinutesDialog(initial: minutes),
    ).then((value) {
      if (value != null) onChanged(value, seconds);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _Stepper(
          label: 'min',
          value: minutes,
          onDecrement:
              minutes > 0 ? () => onChanged(minutes - 1, seconds) : null,
          onIncrement:
              minutes < 999 ? () => onChanged(minutes + 1, seconds) : null,
          onTapValue: () => _editMinutes(context),
        ),
        const SizedBox(width: 8),
        Text(':',
            style: TextStyle(
                fontSize: 24, color: Theme.of(context).colorScheme.onSurface)),
        const SizedBox(width: 8),
        _Stepper(
          label: 'sek',
          value: seconds,
          onDecrement: seconds > 0
              ? () => onChanged(minutes, seconds - 5 < 0 ? 0 : seconds - 5)
              : null,
          onIncrement:
              seconds < 55 ? () => onChanged(minutes, seconds + 5) : null,
        ),
      ],
    );
  }
}

/// Dialog that lets the user type an exact number of minutes.
class _MinutesDialog extends StatefulWidget {
  const _MinutesDialog({required this.initial});
  final int initial;

  @override
  State<_MinutesDialog> createState() => _MinutesDialogState();
}

class _MinutesDialogState extends State<_MinutesDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
        text: widget.initial == 0 ? '' : widget.initial.toString());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _confirm() {
    final v = int.tryParse(_ctrl.text.trim());
    if (v != null && v >= 0 && v <= 999) {
      Navigator.of(context).pop(v);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ange minuter'),
      content: TextField(
        controller: _ctrl,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: const InputDecoration(
          suffixText: 'min',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (_) => _confirm(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Avbryt'),
        ),
        FilledButton(
          onPressed: _confirm,
          child: const Text('OK'),
        ),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.onDecrement,
    required this.onIncrement,
    this.onTapValue,
  });

  final String label;
  final int value;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  /// Optional callback when the user taps the value display (e.g. to enter an exact number).
  final VoidCallback? onTapValue;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final valueText = Text(
      value.toString().padLeft(2, '0'),
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w400),
    );

    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 11)),
        Row(
          children: [
            IconButton(
              onPressed: onDecrement,
              icon: const Icon(Icons.remove, size: 18),
            ),
            SizedBox(
              width: onTapValue == null ? 40 : 56,
              child: onTapValue != null
                  ? Tooltip(
                      message: 'Ange exakt antal',
                      child: InkWell(
                        onTap: onTapValue,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: valueText,
                        ),
                      ),
                    )
                  : valueText,
            ),
            IconButton(
              onPressed: onIncrement,
              icon: const Icon(Icons.add, size: 18),
            ),
          ],
        ),
        if (onTapValue != null)
          Text(
            'trycka för att ange',
            style: TextStyle(fontSize: 9, color: cs.onSurfaceVariant),
          ),
      ],
    );
  }
}
