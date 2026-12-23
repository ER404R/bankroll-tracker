import 'dart:convert';

import 'package:flutter/material.dart';

import 'domain.dart';
import 'glass.dart';

/// Shows source facts without interpreting uncertain event dates/stack precision.
class SourceRecordView extends StatelessWidget {
  final Json record;
  const SourceRecordView({super.key, required this.record});
  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    final captured = record['sourceRecord'];
    final source = captured is Map ? captured : <String, dynamic>{};
    final fields = source['fields_display'];
    final history = source['history_events_display'];
    final limits = source['known_limits'];
    // Flat section-heading grammar shared with the dashboard cards.
    Widget section(String text) => Text(
      text,
      style: t == null
          ? const TextStyle(fontWeight: FontWeight.bold)
          : TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              letterSpacing: .1,
              color: t.textPrimary,
            ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Originalangaben der Quelle')),
      body: ListView(
        // Glass list gutters follow the shared 12 px scale (CONVERGED §4).
        padding: t == null
            ? const EdgeInsets.all(16)
            : const EdgeInsets.fromLTRB(12, 16, 12, 16),
        children: [
          Text(
            '${record['date'] ?? ''} · Quell-ID ${record['sourceId'] ?? ''}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Diese Angaben sind unverändert aus der Importdatei erhalten. Sie werden durch spätere Bearbeitungen des Eintrags nicht überschrieben.',
            style: TextStyle(color: t?.textSecondary),
          ),
          if ((record['note'] ?? '').toString().isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: SelectableText(record['note'].toString()),
            ),
          if (fields is Map) ...[
            Divider(color: t?.rowRule),
            section('Erfasste Felder'),
            for (final e in fields.entries)
              ListTile(
                dense: true,
                title: Text(e.key.toString()),
                subtitle: SelectableText(e.value.toString()),
              ),
          ],
          Divider(color: t?.rowRule),
          section('Erfasster Verlauf'),
          if (history is List && history.isNotEmpty)
            for (final event in history)
              if (event is Map)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: SelectableText(
                    (event['source_fragments'] is List
                        ? (event['source_fragments'] as List)
                              .map(
                                (v) => switch (v) {
                                  'arrow_up' => '↑',
                                  'arrow_down' => '↓',
                                  'arrow_right' => '→',
                                  _ => v.toString(),
                                },
                              )
                              .join(' ')
                        : event.toString()),
                  ),
                ),
          if (history is! List || history.isEmpty)
            Text(
              'Kein Verlauf in diesem Quellbeleg enthalten.',
              style: TextStyle(color: t?.textSecondary),
            ),
          if (source['history_coverage'] != null)
            Text(
              source['history_coverage'].toString(),
              style: TextStyle(color: t?.textSecondary),
            ),
          if (limits is List)
            for (final warning in limits)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(warning.toString()),
              ),
          ExpansionTile(
            title: const Text('Vollständiger Quellbeleg'),
            children: [
              t == null
                  ? SelectableText(
                      const JsonEncoder.withIndent('  ').convert(record),
                    )
                  : GlassWell(
                      padding: const EdgeInsets.all(10),
                      child: SelectableText(
                        const JsonEncoder.withIndent('  ').convert(record),
                      ),
                    ),
            ],
          ),
        ],
      ),
    );
  }
}
