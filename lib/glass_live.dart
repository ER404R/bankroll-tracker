import 'package:flutter/material.dart';

import 'domain.dart';
import 'glass.dart';
import 'session_chart.dart';

/// Presentation only. Live actions and persistence are shared with classic.
class GlassLiveDashboard extends StatelessWidget {
  const GlassLiveDashboard({
    super.key,
    required this.elapsed,
    required this.stack,
    required this.location,
    required this.entry,
    required this.pauseDuration,
    required this.paused,
    required this.money,
    required this.truePerformance,
    required this.onPause,
    required this.onReminder,
    required this.onFinish,
    required this.onDiscard,
    required this.onEvent,
  });

  final String elapsed;
  final int stack;
  final String location;
  final Entry entry;
  final String pauseDuration;
  final bool paused;
  final String Function(num) money;
  final bool truePerformance;
  final VoidCallback onPause;
  final VoidCallback onReminder;
  final VoidCallback onFinish;
  final VoidCallback onDiscard;

  /// Emits one of `'stack'`, `'note'`, `'rebuy'`, `'addon'`.
  final ValueChanged<String> onEvent;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(child: _status(t)),
        GlassCard(child: _metricsAndActions(t)),
        GlassCard(child: _chartAndFinish(t)),
      ],
    );
  }

  Widget _status(GlassTokens t) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: paused ? t.textSecondary : t.accentBright,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                paused ? 'Session pausiert' : 'Session läuft',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: t.textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Calm pale timer, tabular figures; scaleDown keeps 320 dp and
        // large text scales overflow-free.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            elapsed,
            style: TextStyle(
              fontSize: 40,
              height: 1.15,
              fontWeight: FontWeight.w600,
              color: t.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${entry.kind} · $location',
          style: TextStyle(fontSize: 13, color: t.textSecondary),
        ),
      ],
    ),
  );

  Widget _metricsAndActions(GlassTokens t) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassWell(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Column(
            children: [
              Row(
                children: [
                  _metric(t, money(entry.invested), 'Investiert'),
                  _metric(t, money(stack), 'Aktueller Stack'),
                ],
              ),
              Row(
                children: [
                  _metric(
                    t,
                    '${entry.n('rebuys')} / ${entry.n('addOns')}',
                    'Rebuys / Add-ons',
                  ),
                  _metric(t, pauseDuration, 'Pause'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => onEvent('stack'),
          child: const Text('Stack aktualisieren'),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => onEvent('rebuy'),
                child: _fitText('Rebuy'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => onEvent('addon'),
                child: _fitText('Add-on'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => onEvent('note'),
                child: _fitText('Notiz'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onPause,
          icon: Icon(paused ? Icons.play_arrow : Icons.pause),
          label: Text(paused ? 'Fortsetzen' : 'Pause starten'),
        ),
        if (paused)
          TextButton.icon(
            onPressed: onReminder,
            icon: const Icon(Icons.alarm),
            label: const Text('Pausen-Timer setzen'),
          ),
      ],
    ),
  );

  Widget _chartAndFinish(GlassTokens t) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SessionChart(
          entry: entry,
          active: true,
          truePerformance: truePerformance,
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: onFinish, child: const Text('Session beenden')),
        TextButton(
          onPressed: onDiscard,
          child: Text('Verwerfen', style: TextStyle(color: t.negative)),
        ),
      ],
    ),
  );

  // Mixed-case secondary label above a stronger neutral figure, same
  // hierarchy as the Home metrics; FittedBox keeps narrow cells safe.
  Widget _metric(GlassTokens t, String value, String label) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fitText(label, size: 12, color: t.textSecondary),
          const SizedBox(height: 2),
          _fitText(
            value,
            size: 15,
            weight: FontWeight.w600,
            color: t.textPrimary,
          ),
        ],
      ),
    ),
  );

  Widget _fitText(
    String text, {
    double size = 14,
    FontWeight? weight,
    Color? color,
  }) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      text,
      style: TextStyle(fontSize: size, fontWeight: weight, color: color),
    ),
  );
}
