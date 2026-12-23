import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:felt_ledger/domain.dart';
import 'package:felt_ledger/import_format.dart';
import 'package:felt_ledger/import_repository.dart';
import 'package:felt_ledger/repository.dart';

Json sample({String id = 'cash-1'}) => {
  'sourceId': id,
  'kind': 'cash_game',
  'currency': 'EUR',
  'date': '2025-03-04',
  'start': '2025-03-04T21:00',
  'end': '2025-03-05T01:00',
  'durationSeconds': 10800,
  'tableSize': 'Short-Handed',
  'location': {'name': 'Test Room', 'room': 'Home Game'},
  'game': {
    'name': 'Texas Holdem',
    'limit': 'NL',
    'smallBlind': '0.05',
    'bigBlind': '0.10',
  },
  'money': {
    'buyIn': '10.1234',
    'cashOut': '30.5678',
    'rebuyCost': '5',
    'addonCost': '2',
    'bounty': '0',
  },
  'result': '13.4444',
  'note': 'Synthetic note\nwith a newline',
  'sourceRecord': {
    'history_events_display': [
      {
        'time_display': '22:00',
        'source_fragments': ['unknown detail'],
      },
    ],
    'unknown': 'preserve me',
  },
};
Json envelope(List<Json> records, {String source = 'synthetic-source'}) => {
  'format': 'bankroll-tracker-import',
  'version': 1,
  'source': {'id': source, 'name': 'Synthetic fixture'},
  'currency': 'EUR',
  'coverage': {
    'sessions': 'mapped',
    'events': 'preserved-only',
    'settings': 'missing',
  },
  'warnings': ['Synthetic partial capture'],
  'expected': {
    'count': records.length,
    'balanceEffect': decimal(records.fold(0, (s, r) => s + amount(r['result'])))
        .replaceAll(',', '.'),
  },
  'records': records,
  'unknownRoot': {
    'retain': [1, 2, 3],
  },
};
ImportDocument document(Json data) =>
    ImportDocument.parse(utf8.encode(jsonEncode(data)));

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  group('exactMoney parses dot-decimal directly (not German thousands)', () {
    test('3-digit fractional group stays decimal', () {
      expect(exactMoney('1.234'), 12340); // 1.234, not 1234
    });
    test('whole number', () {
      expect(exactMoney('3'), 30000);
    });
    test('smallest negative unit', () {
      expect(() => exactMoney('-0.0001'), returnsNormally);
      expect(exactMoney('-0.0001'), -1);
    });
    test('4-digit and 2-digit fractions', () {
      expect(exactMoney('10.1234'), 101234);
      expect(exactMoney('12.50'), 125000);
      expect(exactMoney('0.5'), 5000);
    });
    test('rejects malformed amounts', () {
      expect(() => exactMoney('1,234'), throwsFormatException);
      expect(() => exactMoney('abc'), throwsFormatException);
      expect(() => exactMoney('1.23456'), throwsFormatException);
    });
  });
  test('imported tournament definitions have a distinct type and no cash-stakes label', () async {
    final cash = sample();
    final tournament = sample(id: 'tournament-1')..['kind'] = 'tournament';
    tournament['game'] = {
      ...(tournament['game'] as Map),
      'smallBlind': '0',
      'bigBlind': '0',
    };
    final doc = ImportDocument.parse(
      utf8.encode(jsonEncode(envelope([cash, tournament]))),
    );
    expect(doc.records[0].game['gameType'], 'cash_game');
    expect(doc.records[1].game['gameType'], 'tournament');
    final repo = await LedgerRepository.open(path: inMemoryDatabasePath);
    final imports = ImportRepository(repo);
    final batch = await imports.commit(await imports.preview(doc));
    final games = await repo.definitions('game');
    expect(games.map((g) => g['gameType']).toSet(), {
      'cash_game',
      'tournament',
    });
    expect(
      (await repo.entries())
          .where((e) => e.kind == 'Turnier')
          .single
          .n('buyIn'),
      amount('10.1234'),
    );
    await imports.rollback(batch);
    expect(await repo.entries(), isEmpty);
    await repo.db.close();
  });
  test('format preserves decimal precision, original data, duration and overnight times', () {
    final doc = document(envelope([sample()]));
    final e = doc.records.single.materialize('a', 'b', 'c', 'd', 'e', 's');
    expect(e.profit(), 134444);
    expect(e.n('buyIn'), 101234);
    expect(e.seconds, 10800);
    expect(e.n('breakSeconds'), 0);
    expect(e.end.day, 5);
    expect(e.events, isEmpty);
    expect(e.data['sourceRecord']['sourceRecord']['unknown'], 'preserve me');
    expect(doc.data['unknownRoot'], {
      'retain': [1, 2, 3],
    });
  });
  test('malformed dates, amounts, mixed currencies, duplicate IDs and mismatched totals reject entire file', () {
    final variants = <Json>[
      {
        ...envelope([sample()]),
        'version': 2,
      },
      envelope([sample(), sample()]),
      envelope([
        {...sample(), 'currency': 'USD'},
      ]),
      envelope([
        {...sample(), 'date': '2025-02-30'},
      ]),
      envelope([
        {...sample(), 'start': '2025-03-04T25:00'},
      ]),
      envelope([
        {...sample(), 'end': '2025-03-03T20:00'},
      ]),
      envelope([
        {...sample(), 'durationSeconds': 20000},
      ]),
      envelope([
        {
          ...sample(),
          'money': {...sample()['money'], 'buyIn': 10.1234},
        },
      ]),
      envelope([
        {
          ...sample(),
          'money': {...sample()['money'], 'buyIn': '10.12345'},
        },
      ]),
      {
        ...envelope([sample()]),
        'expected': {'count': 9, 'balanceEffect': '13.4444'},
      },
    ];
    for (final value in variants) {
      expect(() => document(value), throwsFormatException);
    }
    expect(
      () => ImportDocument.parse(utf8.encode('{"format":')),
      throwsFormatException,
    );
    expect(() => ImportDocument.parse([0xff, 0xfe]), throwsFormatException);
    expect(
      () => ImportDocument.parse(List.filled(ImportDocument.maxBytes + 1, 0)),
      throwsFormatException,
    );
  });
  test(
    'transfers and staking preserve balance without counting played sessions',
    () {
      final records = [
        {
          'sourceId': 'd',
          'kind': 'deposit',
          'currency': 'EUR',
          'date': '2025-01-01',
          'money': {'amount': '12.50'},
          'result': '12.50',
        },
        {
          'sourceId': 'w',
          'kind': 'withdrawal',
          'currency': 'EUR',
          'date': '2025-01-01',
          'money': {'amount': '2.25'},
          'result': '-2.25',
        },
        {
          'sourceId': 's',
          'kind': 'staking',
          'currency': 'EUR',
          'date': '2025-01-01',
          'money': {
            'stakingBoughtCost': '5',
            'stakingBoughtReturn': '9',
            'stakingSettlement': '-1',
          },
          'result': '3',
        },
      ];
      final doc = document(envelope(records));
      final entries = doc.records
          .map((r) => r.materialize(r.sourceId, 'b', '', '', 'batch', 'source'))
          .toList();
      expect(Totals(entries).balanceEffect, 132500);
      expect(Totals(entries).sessions, isEmpty);
    },
  );
  test('preview/cancel do not mutate, commit persists, repeat and overlapping imports skip by source ID', () async {
    final directory = await Directory.systemTemp.createTemp(
      'bankroll-import-test-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/db';
    var repo = await LedgerRepository.open(path: path);
    var importer = ImportRepository(repo);
    final doc = document(envelope([sample()]));
    final p = await importer.preview(doc);
    expect(await repo.entries(), isEmpty);
    expect(await importer.history(), isEmpty);
    final batch = await importer.commit(p);
    expect(await importer.sourceBytes(batch), doc.bytes);
    final archive = jsonDecode(utf8.decode(await importer.archiveBytes(batch)));
    expect(archive['metadata']['snapshot']['entries'], isEmpty);
    expect(base64Decode(archive['sourceBase64']), doc.bytes);
    await repo.db.close();
    repo = await LedgerRepository.open(path: path);
    importer = ImportRepository(repo);
    addTearDown(repo.db.close);
    expect((await repo.entries()).single.seconds, 10800);
    final repeat = await importer.preview(doc);
    expect(repeat.duplicates.length, 1);
    expect(repeat.canImport, isFalse);
    final overlap = await importer.preview(
      document(envelope([sample(), sample(id: 'cash-2')])),
    );
    expect(overlap.additions.length, 1);
    expect(overlap.duplicates.length, 1);
    expect(overlap.possibleDuplicates.length, 1);
    await expectLater(importer.commit(overlap), throwsFormatException);
    await importer.commit(overlap, allowPossibleDuplicates: true);
    expect((await repo.entries()).length, 2);
    final changed = await importer.preview(
      document(
        envelope([
          {...sample(), 'note': 'changed source'},
        ]),
      ),
    );
    expect(changed.conflicts.length, 1);
    expect(changed.canImport, isFalse);
  });
  test(
    'reimporting identical location and game reuses existing definitions',
    () async {
      final repo = await LedgerRepository.open(path: inMemoryDatabasePath);
      addTearDown(repo.db.close);
      final importer = ImportRepository(repo);
      await importer.commit(
        await importer.preview(document(envelope([sample()]))),
      );
      expect((await repo.definitions('location')).length, 1);
      expect((await repo.definitions('game')).length, 1);
      // Second batch: different source ID but identical location/game content.
      await importer.commit(
        await importer.preview(document(envelope([sample(id: 'cash-2')]))),
        allowPossibleDuplicates: true,
      );
      // No duplicate same-content definitions were created across batches.
      expect((await repo.definitions('location')).length, 1);
      expect((await repo.definitions('game')).length, 1);
      final entries = await repo.entries();
      expect(entries.length, 2);
      expect(entries[0].s('location'), entries[1].s('location'));
      expect(entries[0].s('game'), entries[1].s('game'));
    },
  );
  test(
    'stale previews and currency mismatch fail without changing entries',
    () async {
      final repo = await LedgerRepository.open(path: inMemoryDatabasePath);
      addTearDown(repo.db.close);
      final importer = ImportRepository(repo),
          doc = document(envelope([sample()]));
      final p = await importer.preview(doc);
      await repo.setState('preferences', {'currency': 'EUR'});
      await expectLater(importer.commit(p), throwsFormatException);
      expect(await repo.entries(), isEmpty);
      final bank = (await repo.definitions('bankroll')).single;
      await repo.saveDefinition('bankroll', {...bank, 'currency': 'USD'});
      await expectLater(importer.preview(doc), throwsFormatException);
    },
  );
  test('SQL failure mid-batch rolls back entries, definitions and archive atomically', () async {
    final repo = await LedgerRepository.open(path: inMemoryDatabasePath);
    addTearDown(repo.db.close);
    final importer = ImportRepository(repo);
    await repo.db.execute(
      "CREATE TRIGGER fail_second BEFORE INSERT ON entries WHEN (SELECT COUNT(*) FROM entries)>0 BEGIN SELECT RAISE(ABORT, 'simulated disk failure'); END",
    );
    final p = await importer.preview(
      document(envelope([sample(), sample(id: 'second')])),
    );
    await expectLater(importer.commit(p), throwsA(isA<DatabaseException>()));
    expect(await repo.entries(), isEmpty);
    expect(await repo.definitions('location'), isEmpty);
    expect(await importer.history(), isEmpty);
  });
  test('rollback preserves unrelated changes, blocks edited imports, and permits reimport after undo', () async {
    final repo = await LedgerRepository.open(path: inMemoryDatabasePath);
    addTearDown(repo.db.close);
    final importer = ImportRepository(repo),
        doc = document(envelope([sample()]));
    final batch = await importer.commit(await importer.preview(doc));
    final imported = (await repo.entries()).single;
    final original = Map<String, dynamic>.from(imported.data);
    await repo.setState('preferences', {'theme': 'dark'});
    imported.data['note'] = 'owner edit';
    await repo.saveEntry(imported);
    await expectLater(importer.rollback(batch), throwsFormatException);
    expect((await repo.entries()).single.s('note'), 'owner edit');
    await repo.saveEntry(Entry(original));
    final unrelated = Entry({
      ...original,
      'id': newId(),
      'note': 'unrelated',
      'import': null,
    });
    await repo.saveEntry(unrelated);
    await importer.rollback(batch);
    expect((await repo.entries()).single.id, unrelated.id);
    expect(await repo.state('preferences'), {'theme': 'dark'});
    expect((await repo.definitions('location')).length, 1); // still referenced
    expect((await importer.preview(doc)).additions.length, 1);
  });
  test('snapshot recovery previews current state, rejects stale confirmation and restores prior facts', () async {
    final repo = await LedgerRepository.open(path: inMemoryDatabasePath);
    addTearDown(repo.db.close);
    final service = ImportRepository(repo);
    await repo.setState('preferences', {'theme': 'before'});
    final doc = document(envelope([sample()]));
    final batch = await service.commit(await service.preview(doc));
    final stale = await service.snapshotPreview(batch);
    final entry = (await repo.entries()).single;
    entry.data['note'] = 'edited';
    await repo.saveEntry(entry);
    await expectLater(
      service.restoreSnapshot(batch, stale['revision']),
      throwsFormatException,
    );
    expect((await repo.entries()).single.s('note'), 'edited');
    await repo.setState('preferences', {'theme': 'after'});
    final preview = await service.snapshotPreview(batch);
    expect(preview['beforeCount'], 0);
    expect(preview['currentCount'], 1);
    await service.restoreSnapshot(batch, preview['revision']);
    expect(await repo.entries(), isEmpty);
    expect(await repo.definitions('location'), isEmpty);
    expect(await repo.state('preferences'), {'theme': 'before'});
    expect((await service.history()).single['status'], 'rolledBack');
    expect((await service.preview(doc)).additions.length, 1);
  });
  group('archive payload compression is lossless and backward compatible', () {
    test('committed payloads are compressed, readable and exportable', () async {
      final repo = await LedgerRepository.open(path: inMemoryDatabasePath);
      addTearDown(repo.db.close);
      final service = ImportRepository(repo);
      final doc = document(envelope([sample()]));
      final batch = await service.commit(await service.preview(doc));
      // Round-trip: the decoded bytes are the original source file.
      expect(await service.sourceBytes(batch), doc.bytes);
      final archive = jsonDecode(utf8.decode(await service.archiveBytes(batch)));
      expect(base64Decode(archive['sourceBase64']), doc.bytes);
      expect(archive['format'], 'bankroll-tracker-import-archive');
      expect(archive['version'], 1);
      // The stored blob carries the self-describing magic and is smaller.
      final stored = (await repo.db.query(
        'migration_archive',
        where: 'id=?',
        whereArgs: [batch],
      )).single['payload'] as List;
      expect(stored.take(4).toList(), [0x4c, 0x52, 0x5a, 0x31]);
      expect(stored.length, lessThan(doc.bytes.length));
      // Re-import detection is unaffected by the envelope.
      final repeat = await service.preview(doc);
      expect(repeat.duplicates.length, 1);
    });
    test('legacy raw rows stay readable next to compressed rows', () async {
      final repo = await LedgerRepository.open(path: inMemoryDatabasePath);
      addTearDown(repo.db.close);
      final service = ImportRepository(repo);
      // Simulate a pre-upgrade archive row: raw source bytes, no envelope.
      final legacyDoc = document(envelope([sample(id: 'legacy-row')]));
      final legacyMeta = jsonEncode({
        'status': 'imported',
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'sourceId': legacyDoc.sourceId,
        'sourceName': legacyDoc.sourceName,
        'sha256': legacyDoc.hash,
        'currency': 'EUR',
        'count': 1,
        'effect': 0,
        'records': [],
        'definitions': [],
        'snapshot': {
          'definitions': [],
          'entries': [],
          'state': [],
        },
        'priorStatuses': {},
        'coverage': legacyDoc.coverage,
        'warnings': legacyDoc.warnings,
      });
      final legacyId = newId();
      await repo.db.insert('migration_archive', {
        'id': legacyId,
        'payload': legacyDoc.bytes,
        'metadata': legacyMeta,
      });
      expect(await service.sourceBytes(legacyId), legacyDoc.bytes);
      final legacyArchive = jsonDecode(utf8.decode(await service.archiveBytes(legacyId)));
      expect(base64Decode(legacyArchive['sourceBase64']), legacyDoc.bytes);
      // A fresh commit alongside it is compressed and still readable.
      final doc = document(envelope([sample()]));
      final batch = await service.commit(await service.preview(doc));
      expect(await service.sourceBytes(batch), doc.bytes);
      expect(await service.sourceBytes(legacyId), legacyDoc.bytes);
    });
    test('corrupted compressed payloads fail loudly', () async {
      final repo = await LedgerRepository.open(path: inMemoryDatabasePath);
      addTearDown(repo.db.close);
      final service = ImportRepository(repo);
      final doc = document(envelope([sample()]));
      final batch = await service.commit(await service.preview(doc));
      await repo.db.execute(
        'UPDATE migration_archive SET payload = ? WHERE id = ?',
        [
          // Magic + truncated garbage: not a valid gzip stream.
          Uint8List.fromList(<int>[0x4c, 0x52, 0x5a, 0x31, 0x00, 0x01, 0x02]),
          batch,
        ],
      );
      await expectLater(service.sourceBytes(batch), throwsFormatException);
      await expectLater(service.archiveBytes(batch), throwsFormatException);
    });
    test('legacy database reopens and its archive rows survive the upgrade', () async {
      final dir = await Directory.systemTemp.createTemp('felt-ledger-import-migration-');
      final path = '${dir.path}/legacy.db';
      final legacy = await openDatabase(
        path,
        version: 1,
        onCreate: (db, v) async {
          await db.execute(
            'CREATE TABLE definitions(id TEXT PRIMARY KEY, category TEXT NOT NULL, payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE entries(id TEXT PRIMARY KEY, bankroll TEXT NOT NULL REFERENCES definitions(id), payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE state(key TEXT PRIMARY KEY, payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE migration_archive(id TEXT PRIMARY KEY, payload BLOB NOT NULL, metadata TEXT NOT NULL)',
          );
          final id = newId();
          await db.insert('definitions', {
            'id': id,
            'category': 'bankroll',
            'payload': jsonEncode({
              'id': id,
              'name': 'Legacy Bankroll',
              'currency': 'EUR',
              'opening': 0,
              'included': true,
            }),
          });
        },
      );
      final legacyDoc = document(envelope([sample(id: 'legacy-upgrade')]));
      await legacy.insert('migration_archive', {
        'id': newId(),
        'payload': legacyDoc.bytes,
        'metadata': jsonEncode({
          'status': 'imported',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'sourceId': legacyDoc.sourceId,
          'sourceName': legacyDoc.sourceName,
          'sha256': legacyDoc.hash,
          'currency': 'EUR',
          'count': 1,
          'effect': 0,
          'records': [],
          'definitions': [],
          'snapshot': {'definitions': [], 'entries': [], 'state': []},
          'priorStatuses': {},
          'coverage': legacyDoc.coverage,
          'warnings': legacyDoc.warnings,
        }),
      });
      await legacy.close();
      // Reopen through the real upgrade path (v1 -> v2).
      final repo = await LedgerRepository.open(path: path);
      addTearDown(repo.db.close);
      expect((await repo.definitions('bankroll')).single['name'], 'Legacy Bankroll');
      final service = ImportRepository(repo);
      final rows = await repo.db.query('migration_archive');
      expect(rows.single['payload'] as List, legacyDoc.bytes);
      expect(await service.sourceBytes(rows.single['id'] as String), legacyDoc.bytes);
      // A new commit on the upgraded database is compressed and readable.
      final doc = document(envelope([sample()]));
      final batch = await service.commit(await service.preview(doc));
      expect(await service.sourceBytes(batch), doc.bytes);
      await repo.db.close();
      await dir.delete(recursive: true);
    });
    test('upgrade preserves entries, live state and settings, and adds players additively', () async {
      final dir = await Directory.systemTemp.createTemp('felt-ledger-data-migration-');
      final path = '${dir.path}/legacy.db';
      final legacy = await openDatabase(
        path,
        version: 1,
        onCreate: (db, v) async {
          await db.execute(
            'CREATE TABLE definitions(id TEXT PRIMARY KEY, category TEXT NOT NULL, payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE entries(id TEXT PRIMARY KEY, bankroll TEXT NOT NULL REFERENCES definitions(id), payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE state(key TEXT PRIMARY KEY, payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE migration_archive(id TEXT PRIMARY KEY, payload BLOB NOT NULL, metadata TEXT NOT NULL)',
          );
          final bank = newId();
          await db.insert('definitions', {
            'id': bank,
            'category': 'bankroll',
            'payload': jsonEncode({
              'id': bank,
              'name': 'Legacy Bankroll',
              'currency': 'EUR',
              'opening': 0,
              'included': true,
            }),
          });
          final entry = Entry({
            'id': newId(),
            'bankroll': bank,
            'kind': kinds[0],
            'currency': 'EUR',
            'buyIn': 100000,
            'cashOut': 120000,
            'start': '2026-01-01T10:00:00',
            'end': '2026-01-01T12:00:00',
            'note': 'preserved',
          });
          await db.insert('entries', {
            'id': entry.id,
            'bankroll': bank,
            'payload': jsonEncode(entry.data),
          });
          await db.insert('state', {
            'key': 'preferences',
            'payload': jsonEncode({'theme': 'dark', 'handsLive': 33}),
          });
          await db.insert('state', {
            'key': 'live',
            'payload': jsonEncode({...entry.data, 'id': newId()}),
          });
        },
      );
      await legacy.close();
      // Reopen through the real upgrade path (v1 -> v2).
      final repo = await LedgerRepository.open(path: path);
      addTearDown(repo.db.close);
      // The entry, its money and settings survive unchanged.
      final e = (await repo.entries()).single;
      expect(e.n('buyIn'), 100000);
      expect(e.n('cashOut'), 120000);
      expect(e.s('note'), 'preserved');
      expect((await repo.state('preferences')), {'theme': 'dark', 'handsLive': 33});
      expect((await repo.state('live'))['id'], isNotNull);
      // The additive migration created the players table without touching data.
      expect(await repo.players(), isEmpty);
      final player = await repo.createPlayer('Migriert');
      expect((await repo.players()).single.id, player.id);
      await repo.db.close();
      await dir.delete(recursive: true);
    });
  });
}
