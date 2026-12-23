import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import 'domain.dart';
import 'glass.dart';
import 'staking.dart';

String eventName(String kind) => switch (kind) {
  'rebuy' => 'Rebuy',
  'addon' => 'Add-on',
  'stack' => 'Stack',
  'note' => 'Notiz',
  'break' => 'Pause',
  _ => kind,
};

class StackPoint {
  final DateTime at;
  final int stack, profit;
  StackPoint(this.at, this.stack, this.profit);
}

List<StackPoint> stackPoints(
  Entry entry, {
  bool active = false,
  bool truePerformance = true,
}) {
  final points = [StackPoint(entry.start, entry.n('buyIn'), 0)];
  var invested = entry.n('buyIn');
  var rebuySpent = 0;
  final soldBp = effectiveSoldBp(entry);
  final rebuyShare = stakingRebuyShare(entry);
  final indexed = entry.events.asMap().entries.toList()
    ..sort((a, b) {
      // Order by the actual instant, not the ISO string: mixed UTC/local
      // offsets would sort lexicographically in the wrong order. Ties keep
      // the original index order.
      final c = DateTime.parse(a.value['at'] as String).compareTo(
        DateTime.parse(b.value['at'] as String),
      );
      return c == 0 ? a.key.compareTo(b.key) : c;
    });
  final events = indexed.map((e) => e.value);
  for (final event in events) {
    if (event['kind'] == 'rebuy' || event['kind'] == 'addon') {
      final value = (event['value'] as num).toInt();
      invested += value;
      rebuySpent += value;
    }
    if (event['kind'] == 'stack') {
      final stack = (event['value'] as num).toInt();
      final raw = stack - invested;
      // Same share correction as profit()/stakedProfit(): with an unshared
      // rebuy the backer share also comes off the rebuy spent so far, so the
      // intermediate points stay consistent with the final profit() point.
      final staked =
          raw * (10000 - soldBp) ~/ 10000 -
          (rebuyShare ? 0 : soldBp * rebuySpent ~/ 10000);
      points.add(
        StackPoint(
          DateTime.parse(event['at']).toLocal(),
          stack,
          truePerformance ? staked : raw,
        ),
      );
    }
  }
  if (!active) {
    points.add(
      StackPoint(
        entry.end,
        entry.n('cashOut'),
        entry.profit(truePerformance: truePerformance),
      ),
    );
  }
  return points;
}

Color _profitInk(int profit, GlassTokens? t) {
  if (profit == 0 && t != null) return t.textSecondary;
  return profit > 0
      ? t?.positive ?? const Color(0xff21da16)
      : t?.negative ?? const Color(0xfff15d6b);
}

class SessionChart extends StatelessWidget {
  final Entry entry;
  final bool active, truePerformance;
  const SessionChart({
    super.key,
    required this.entry,
    this.active = false,
    this.truePerformance = true,
  });
  void showEvents(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Erfasste Ereignisse'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Linien verbinden nur Start, Ende und erfasste Stack-Werte. Ausgaben, Bountys und Abrechnung fließen am Ende in den Netto-Profit ein.',
                ),
                const SizedBox(height: 16),
                if (entry.events.isEmpty)
                  const Text('Keine zusätzlichen Ereignisse erfasst.'),
                ...entry.events.map((e) {
                  final value = e['kind'] == 'note'
                      ? e['note'] ?? ''
                      : e['value'] == null
                      ? ''
                      : moneyInput((e['value'] as num).toInt());
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      '${DateFormat('dd.MM. HH:mm').format(DateTime.parse(e['at']).toLocal())} · ${eventName(e['kind'])}\n$value',
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Schließen'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The profit line is a gradient ending green/red with the final result;
    // the legend swatch follows that direction instead of claiming a solid
    // red line.
    final t = tokensOf(context);
    final points = stackPoints(
      entry,
      active: active,
      truePerformance: truePerformance,
    );
    final awaitingStack = active && points.length == 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Stack gestrichelt, Profit als Farbverlauf mit Fläche und Nulllinie. Erfasste Ereignisse öffnen.',
          button: true,
          child: InkWell(
            onTap: () => showEvents(context),
            // Chart plot in a recessed well (CONVERGED §8 item 4).
            child: t == null
                ? SizedBox(
                    height: 180,
                    child: CustomPaint(
                      painter: _SessionPainter(entry, active, truePerformance),
                      size: Size.infinite,
                    ),
                  )
                : GlassWell(
                    chart: true,
                    padding: const EdgeInsets.all(8),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          height: awaitingStack ? 126 : 180,
                          child: CustomPaint(
                            painter: _SessionPainter(
                              entry,
                              active,
                              truePerformance,
                              t,
                            ),
                          ),
                        ),
                        if (awaitingStack)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              'Verlauf ab dem ersten Stack-Update',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: t.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                t == null ? '┄ STACK' : '┄ Stack',
                style: TextStyle(
                  color: t?.stackTrace ?? const Color(0xff62c0da),
                  fontSize: 11,
                ),
              ),
              if (t == null)
                const Text(
                  '&',
                  style: TextStyle(color: Colors.blueGrey, fontSize: 11),
                ),
              Text(
                t == null ? '━ PROFIT' : '━ Profit',
                style: TextStyle(
                  color: _profitInk(points.last.profit, t),
                  fontSize: 11,
                ),
              ),
              Text(
                'R Rebuy · A Add-on · N Notiz',
                style: TextStyle(
                  color: t?.textSecondary ?? Colors.blueGrey,
                  fontSize: t == null ? 10 : 11,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SessionPainter extends CustomPainter {
  final Entry entry;
  final bool active, truePerformance;
  final GlassTokens? t;
  _SessionPainter(this.entry, this.active, this.truePerformance, [this.t]);
  @override
  void paint(Canvas canvas, Size size) {
    final tk = t;
    final points = stackPoints(
      entry,
      active: active,
      truePerformance: truePerformance,
    );
    final end = active ? DateTime.now() : entry.end;
    final span = end.difference(entry.start).inMilliseconds;
    final bounds = ChartBounds.of(points.expand((p) => [p.stack, p.profit]));
    final low = bounds.low, high = bounds.high, delta = bounds.span;
    final top = 18.0, bottom = size.height - 20, w = size.width;
    double x(DateTime d) => span <= 0
        ? 0
        : (d.difference(entry.start).inMilliseconds / span).clamp(0, 1) * w;
    double y(int n) => bottom - (n - low) / delta * (bottom - top);
    final grid = Paint()
      ..color = tk?.gridLine ?? Colors.blueGrey.withValues(alpha: .23)
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final line = top + (bottom - top) * i / 3;
      canvas.drawLine(Offset(0, line), Offset(w, line), grid);
    }
    final zeroY = y(0);
    final plot = Rect.fromLTRB(0, top, w, bottom);
    final profitPath = Path(), stackPath = Path();
    for (var i = 0; i < points.length; i++) {
      final dx = x(points[i].at);
      if (i == 0) {
        profitPath.moveTo(dx, y(points[i].profit));
        stackPath.moveTo(dx, y(points[i].stack));
      } else {
        profitPath.lineTo(dx, y(points[i].profit));
        stackPath.lineTo(dx, y(points[i].stack));
      }
    }
    final area = Path.from(profitPath)
      ..lineTo(x(points.last.at), zeroY)
      ..lineTo(x(points.first.at), zeroY)
      ..close();
    final zeroFraction = ((zeroY - top) / (bottom - top)).clamp(0.0, 1.0);
    canvas.save();
    canvas.clipPath(area);
    canvas.drawRect(
      plot,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            (tk?.positive ?? const Color(0xff21da16)).withValues(alpha: .27),
            (tk?.negative ?? const Color(0xfff15d6b)).withValues(alpha: .07),
            (tk?.negative ?? const Color(0xfff15d6b)).withValues(alpha: .30),
          ],
          stops: [0, zeroFraction, 1],
        ).createShader(plot),
    );
    canvas.restore();
    if (tk == null) {
      canvas.drawLine(
        Offset(0, zeroY),
        Offset(w, zeroY),
        Paint()
          ..color = const Color(0xffadccd7)
          ..strokeWidth = 1.2,
      );
    } else {
      // Labelled dashed zero baseline, always visible (AGENTS/CONVERGED §7).
      final zero = Paint()
        ..color = tk.zeroBaseline
        ..strokeWidth = 1.2;
      for (double dx = 0; dx < w; dx += 9) {
        canvas.drawLine(
          Offset(dx, zeroY),
          Offset(dx + 5 > w ? w : dx + 5, zeroY),
          zero,
        );
      }
    }
    final dashed = Path();
    for (final metric in stackPath.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += 8) {
        dashed.addPath(
          metric.extractPath(start, (start + 4.5).clamp(0, metric.length)),
          Offset.zero,
        );
      }
    }
    canvas.drawPath(
      dashed,
      Paint()
        ..color = tk?.stackTrace ?? const Color(0xff62c0da)
        ..strokeWidth = 1.9
        ..style = PaintingStyle.stroke,
    );
    canvas.drawPath(
      profitPath,
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0xffd2b44c),
            const Color(0xffef9a64),
            _profitInk(points.last.profit, tk),
          ],
        ).createShader(plot)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
    final zeroLabel = TextPainter(
      text: TextSpan(
        text: '0',
        style: TextStyle(
          fontSize: 10,
          color: tk?.textPrimary ?? const Color(0xffdceaf0),
          fontWeight: FontWeight.bold,
          fontFeatures: tk == null
              ? null
              : const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // In all-negative sessions the zero sits at the top, where it would
    // collide with the high value label; move it to the free right side.
    final zeroLabelX = tk != null && zeroY - 14 < top + 12
        ? w - zeroLabel.width - 3
        : 3.0;
    zeroLabel.paint(canvas, Offset(zeroLabelX, zeroY - 14));
    final markers =
        entry.events
            .where(
              (e) =>
                  e['kind'] == 'rebuy' ||
                  e['kind'] == 'addon' ||
                  e['kind'] == 'note',
            )
            .map((e) => (dx: x(DateTime.parse(e['at'])), kind: '${e['kind']}'))
            .toList()
          ..sort((a, b) => a.dx.compareTo(b.dx));
    var lastLetterX = double.negativeInfinity;
    for (final marker in markers) {
      final dx = marker.dx;
      canvas.drawLine(
        Offset(dx, top),
        Offset(dx, bottom),
        Paint()
          ..color = tk?.axisLabel ?? Colors.blueGrey.withValues(alpha: .45)
          ..strokeWidth = 1,
      );
      // Narrow phones: skip a letter that would overlap the previous one;
      // the event dialog still lists every event.
      if (tk != null && dx - lastLetterX < 14) continue;
      final text = TextPainter(
        text: TextSpan(
          text: marker.kind == 'rebuy'
              ? 'R'
              : marker.kind == 'addon'
              ? 'A'
              : 'N',
          style: TextStyle(
            fontSize: tk == null ? 10 : 11,
            color: tk?.axisLabel ?? Colors.blueGrey,
            fontFeatures: tk == null
                ? null
                : const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(dx.clamp(0, w - text.width), 1));
      lastLetterX = dx;
    }
    for (final tuple in [(low, bottom), (high, top)]) {
      final text = TextPainter(
        text: TextSpan(
          text: ('${(tuple.$1 / unit).toStringAsFixed(2)} ${entry.currency}')
              .replaceAll('.', ','),
          style: TextStyle(
            fontSize: tk == null ? 9 : 10,
            color: tk?.axisLabel ?? Colors.blueGrey,
            fontFeatures: tk == null
                ? null
                : const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(3, tuple.$2));
    }
  }

  @override
  bool shouldRepaint(covariant _SessionPainter oldDelegate) => true;
}
