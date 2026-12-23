import 'package:flutter/material.dart';

import 'device_services.dart';
import 'domain.dart';
import 'glass.dart';
import 'import_format.dart';
import 'import_repository.dart';
import 'repository.dart';
import 'source_record_view.dart';

class ImportScreen extends StatefulWidget {
  final LedgerRepository repo;
  const ImportScreen({super.key, required this.repo});
  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  late final service = ImportRepository(widget.repo);
  ImportPreview? preview;
  List<Json> history = [];
  String? error, notice;
  bool busy = false, acknowledged = false, allowSimilar = false;
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final rows = await service.history();
    if (mounted) setState(() => history = rows);
  }

  Future<void> action(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) {
        setState(() => error = e is FormatException ? e.message : e.toString());
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Bestätigen'),
            ),
          ],
        ),
      ) ??
      false;
  String money(int n, String currency) => '${moneyInput(n)} $currency';

  /// Flat heading grammar shared with the Home dashboard (16 px w600).
  Widget heading(String text, GlassTokens? t) => Text(
    text,
    style: t == null
        ? const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)
        : TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: .1,
            color: t.textPrimary,
          ),
  );

  /// One summary figure. Classic renders the old plain label line; glass
  /// splits it into a muted label and an outcome-coloured value that wraps
  /// end-aligned on narrow screens.
  Widget _statRow(String label, String value, num outcome, GlassTokens? t) {
    if (t == null) return Text('$label: $value');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: t.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: outcome < 0
                      ? t.negative
                      : outcome > 0
                      ? t.positive
                      : t.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = preview;
    final t = tokensOf(context);
    // Sorted once; the summary only needs the first and last date.
    final sortedDates = p == null
        ? <String>[]
        : (p.document.records.map((r) => r.date).toList()..sort());
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('JSON importieren')),
        body: ListView(
          // Glass list gutters follow the shared 12 px scale (CONVERGED §4).
          padding: t == null
              ? const EdgeInsets.all(16)
              : const EdgeInsets.fromLTRB(12, 16, 12, 16),
          children: [
            heading('Bankroll-Tracker-Importdatei (.json)', t),
            const SizedBox(height: 8),
            Text(
              'Die Datei wird nur auf diesem Gerät gelesen. Vor dem Speichern siehst du eine Vorschau. Bestehende Einträge werden nicht überschrieben; Startkapital und Einstellungen bleiben erhalten.',
              style: TextStyle(color: t?.textSecondary),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey('pick-import'),
              onPressed: busy
                  ? null
                  : () => action(() async {
                      final bytes = await DeviceServices.pickImportFile();
                      if (bytes == null) return;
                      if (mounted) {
                        setState(() {
                          preview = null;
                          acknowledged = false;
                          allowSimilar = false;
                        });
                      }
                      final doc = ImportDocument.parse(bytes);
                      final next = await service.preview(doc);
                      if (mounted) setState(() => preview = next);
                    }),
              icon: const Icon(Icons.file_open),
              label: const Text('Datei auswählen'),
            ),
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: SelectableText(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (notice != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(notice!, style: TextStyle(color: t?.textSecondary)),
              ),
            if (p != null) ...[
              Divider(color: t?.rowRule),
              heading('Vorschau · ${p.document.sourceName}', t),
              // GlassWell passes its child through in classic mode, so the
              // summary exists once with style branches only.
              GlassWell(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${p.document.records.length} Datensätze · ${p.document.currency}',
                      style: t == null
                          ? null
                          : TextStyle(color: t.textSecondary, fontSize: 12),
                    ),
                    Text(
                      '${sortedDates.first} bis ${sortedDates.last}',
                      style: t == null
                          ? null
                          : TextStyle(color: t.textSecondary, fontSize: 12),
                    ),
                    Text(
                      '${p.additions.length} neu · ${p.duplicates.length} bereits importiert · ${p.conflicts.length} Konflikte',
                      style: t == null
                          ? null
                          : TextStyle(color: t.textSecondary, fontSize: 12),
                    ),
                    if (t != null) const SizedBox(height: 6),
                    _statRow(
                      'Ergebnis aller Quelldatensätze',
                      money(p.document.total, p.document.currency),
                      p.document.total,
                      t,
                    ),
                    _statRow(
                      'Änderung deiner Bankroll',
                      money(p.effect, p.document.currency),
                      p.effect,
                      t,
                    ),
                  ],
                ),
              ),
              Text(
                'Fehlerhafte Dateien werden vollständig abgewiesen. Unbekannte Zusatzfelder bleiben in der gespeicherten Quelldatei erhalten.',
                style: TextStyle(color: t?.textSecondary),
              ),
              ExpansionTile(
                title: const Text('Abdeckung und Hinweise'),
                initiallyExpanded: true,
                children: [
                  for (final c in p.document.coverage.entries)
                    ListTile(
                      dense: true,
                      title: Text(c.key),
                      subtitle: Text(switch (c.value) {
                        'mapped' => 'Übernommen und nutzbar',
                        'preserved-only' => 'Im Quellarchiv erhalten',
                        'missing' => 'Nicht in der Quelle verfügbar',
                        _ => 'Leer, durch Quelle bestätigt',
                      }),
                    ),
                  for (final w in p.document.warnings)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.info_outline),
                      title: Text(w),
                    ),
                ],
              ),
              if (p.conflicts.isNotEmpty)
                Text(
                  'Geänderte Quell-IDs: ${p.conflicts.map((r) => r.sourceId).join(', ')}. Kein automatisches Überschreiben.',
                ),
              if (p.possibleDuplicates.isNotEmpty)
                CheckboxListTile(
                  value: allowSimilar,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => allowSimilar = v!),
                  title: Text(
                    '${p.possibleDuplicates.length} ähnliche bestehende Einträge',
                  ),
                  subtitle: Text(
                    'Quell-IDs: ${p.possibleDuplicates.map((r) => r.sourceId).join(', ')}. Ich habe sie geprüft und möchte diese zusätzlich importieren.',
                  ),
                ),
              ExpansionTile(
                title: const Text('Datensätze prüfen'),
                children: [
                  for (final r in p.document.records)
                    ListTile(
                      dense: true,
                      title: Text(
                        '${r.date} · ${r.entry['kind']} · ${r.location['name'] ?? ''}',
                      ),
                      subtitle: Text('Quell-ID ${r.sourceId}'),
                      trailing: Text(
                        money(r.expectedResult, p.document.currency),
                        style: t == null
                            ? null
                            : TextStyle(
                                fontWeight: FontWeight.w600,
                                color: r.expectedResult < 0
                                    ? t.negative
                                    : r.expectedResult > 0
                                    ? t.positive
                                    : t.textPrimary,
                              ),
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SourceRecordView(record: r.raw),
                        ),
                      ),
                    ),
                ],
              ),
              CheckboxListTile(
                key: const ValueKey('ack-import'),
                value: acknowledged,
                onChanged: busy
                    ? null
                    : (v) => setState(() => acknowledged = v!),
                title: const Text('Vorschau und Einschränkungen geprüft'),
                subtitle: const Text(
                  'Fehlende Angaben gelten nicht als bestätigte Nullwerte. Dieser Import ist kein vollständiges Backup der Original-App.',
                ),
              ),
              FilledButton(
                key: const ValueKey('commit-import'),
                onPressed:
                    busy ||
                        !p.canImport ||
                        !acknowledged ||
                        (p.possibleDuplicates.isNotEmpty && !allowSimilar)
                    ? null
                    : () => action(() async {
                        if (!await confirm(
                          'Import speichern?',
                          '${p.additions.length} neue Einträge hinzufügen? Ein Sicherungsstand und die Quelldatei werden lokal aufbewahrt.',
                        )) {
                          return;
                        }
                        await service.commit(
                          p,
                          allowPossibleDuplicates: allowSimilar,
                        );
                        if (mounted) {
                          setState(() {
                            preview = null;
                            notice =
                                '${p.additions.length} Einträge gespeichert. Abgleich: ${money(p.effect, p.document.currency)}.';
                          });
                        }
                        await refresh();
                      }),
                child: Text('${p.additions.length} Einträge importieren'),
              ),
              TextButton(
                onPressed: busy ? null : () => setState(() => preview = null),
                child: const Text('Vorschau verwerfen'),
              ),
            ],
            Divider(color: t?.rowRule),
            heading('Importverlauf', t),
            for (final h in history)
              glassSurface(
                context,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${h['sourceName']} · ${h['count']} Einträge',
                        style: t == null
                            ? null
                            : TextStyle(
                                fontWeight: FontWeight.w600,
                                color: t.textPrimary,
                              ),
                      ),
                      Text(
                        '${h['createdAt']} · ${h['status'] == 'imported' ? 'Importiert' : 'Zurückgenommen'}',
                        style: TextStyle(color: t?.textSecondary),
                      ),
                      _statRow(
                        'Abgleich',
                        money(h['effect'] as int, h['currency'] as String),
                        h['effect'] as int,
                        t,
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => action(() async {
                                    final bytes = await service.sourceBytes(
                                      h['id'],
                                    );
                                    final saved =
                                        await DeviceServices.saveDocument(
                                          'bankroll-source.json',
                                          bytes,
                                        );
                                    if (mounted) {
                                      setState(
                                        () => notice = saved
                                            ? 'Quelldatei gespeichert.'
                                            : 'Speichern abgebrochen.',
                                      );
                                    }
                                  }),
                            child: const Text('Quelldatei speichern'),
                          ),
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => action(() async {
                                    final bytes = await service.archiveBytes(
                                      h['id'],
                                    );
                                    final saved =
                                        await DeviceServices.saveDocument(
                                          'bankroll-import-archive.json',
                                          bytes,
                                        );
                                    if (mounted) {
                                      setState(
                                        () => notice = saved
                                            ? 'Archiv mit Sicherungsstand gespeichert.'
                                            : 'Speichern abgebrochen.',
                                      );
                                    }
                                  }),
                            child: const Text('Archiv sichern'),
                          ),
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => action(() async {
                                    final snapshot = await service
                                        .snapshotPreview(h['id']);
                                    if (!mounted) return;
                                    if (!await confirm(
                                      'Gesamten Sicherungsstand wiederherstellen?',
                                      'Stand vor diesem Import: ${snapshot['beforeCount']} Einträge. Aktuell: ${snapshot['currentCount']}. Alle seitdem angelegten oder bearbeiteten Einträge, Definitionen, Einstellungen und die laufende Session werden durch den alten Stand ersetzt. Für eine normale Rücknahme bitte „Rückgängig“ verwenden.',
                                    )) {
                                      return;
                                    }
                                    await service.restoreSnapshot(
                                      h['id'],
                                      snapshot['revision'],
                                    );
                                    // The restore is committed; a failing
                                    // reminder cancel must not mask it. Keep
                                    // the success and warn in the notice
                                    // instead of reporting an error.
                                    var noticeText =
                                        'Sicherungsstand wiederhergestellt.';
                                    try {
                                      await DeviceServices.cancelReminder();
                                    } catch (_) {
                                      noticeText +=
                                          ' Erinnerung konnte nicht abgestellt werden.';
                                    }
                                    await refresh();
                                    if (mounted) {
                                      setState(() {
                                        preview = null;
                                        notice = noticeText;
                                      });
                                    }
                                  }),
                            child: const Text(
                              'Sicherungsstand wiederherstellen',
                            ),
                          ),
                          if (h['status'] == 'imported')
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => action(() async {
                                      if (!await confirm(
                                        'Import zurücknehmen?',
                                        'Nur unveränderte Einträge dieses Imports werden entfernt. Bei nachträglichen Änderungen wird abgebrochen. Andere Einträge und Einstellungen bleiben erhalten.',
                                      )) {
                                        return;
                                      }
                                      await service.rollback(h['id']);
                                      await refresh();
                                      if (mounted) {
                                        setState(() {
                                          preview = null;
                                          notice = 'Import zurückgenommen.';
                                        });
                                      }
                                    }),
                              child: const Text('Rückgängig'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
