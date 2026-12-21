import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:felt_ledger/domain.dart';
import 'package:felt_ledger/players.dart';
import 'package:felt_ledger/repository.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test(
    'player store: create, list, rename, dedup, archive and reactivate',
    () async {
      final repo = await LedgerRepository.open(path: inMemoryDatabasePath);
      addTearDown(repo.db.close);
      final alice = await repo.createPlayer('Alice');
      expect(alice.id, isNotEmpty);
      expect(alice.archived, false);
      await repo.createPlayer('Bob');
      expect((await repo.players()).map((p) => p.name), ['Alice', 'Bob']);
      expect((await repo.players(activeOnly: true)).length, 2);
      // Dedup by normalized name: trim + lowercase.
      await expectLater(repo.createPlayer('  alice '), throwsFormatException);
      await expectLater(repo.createPlayer('ALICE'), throwsFormatException);
      expect((await repo.players()).length, 2);
      // Rename keeps the id and rejects duplicates.
      final renamed = await repo.renamePlayer(alice.id, 'Alice Schmidt');
      expect(renamed.id, alice.id);
      expect(renamed.name, 'Alice Schmidt');
      expect((await repo.players()).first.name, 'Alice Schmidt');
      await expectLater(
        repo.renamePlayer(alice.id, 'Bob'),
        throwsFormatException,
      );
      await expectLater(
        repo.renamePlayer('missing', 'X'),
        throwsFormatException,
      );
      // Archive and reactivate.
      await repo.setPlayerArchived(alice.id, true);
      expect((await repo.players(activeOnly: true)).map((p) => p.name), [
        'Bob',
      ]);
      expect((await repo.players()).length, 2);
      expect(
        (await repo.players()).firstWhere((p) => p.id == alice.id).archived,
        true,
      );
      await repo.setPlayerArchived(alice.id, false);
      expect((await repo.players(activeOnly: true)).length, 2);
      // Empty names are rejected.
      await expectLater(repo.createPlayer('   '), throwsFormatException);
      await expectLater(repo.renamePlayer(alice.id, ''), throwsFormatException);
    },
  );

  test('bulk player writes validate everything before writing', () async {
    final repo = await LedgerRepository.open(path: inMemoryDatabasePath);
    addTearDown(repo.db.close);
    await repo.createPlayer('Existing');
    await expectLater(
      repo.bulkSavePlayers([
        Player(id: newId(), name: 'One'),
        Player(id: newId(), name: 'Existing'),
      ]),
      throwsFormatException,
    );
    expect((await repo.players()).map((p) => p.name), ['Existing']);
    await expectLater(
      repo.bulkSavePlayers([
        Player(id: newId(), name: 'Three'),
        Player(id: newId(), name: ' three '),
      ]),
      throwsFormatException,
    );
    expect((await repo.players()).length, 1);
    await repo.bulkSavePlayers([
      Player(id: newId(), name: 'One'),
      Player(id: newId(), name: 'Two'),
    ]);
    expect((await repo.players()).map((p) => p.name), [
      'Existing',
      'One',
      'Two',
    ]);
  });

  test('v1 database upgrades additively and keeps existing data', () async {
    final dir = await Directory.systemTemp.createTemp('felt-ledger-migration-');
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
    await legacy.close();
    final repo = await LedgerRepository.open(path: path);
    addTearDown(repo.db.close);
    expect(
      (await repo.definitions('bankroll')).single['name'],
      'Legacy Bankroll',
    );
    final migrated = await repo.createPlayer('Migriert');
    expect((await repo.players()).single.id, migrated.id);
    await repo.db.close();
    await dir.delete(recursive: true);
  });

  testWidgets('player picker selects existing and creates new players', (
    tester,
  ) async {
    final repo = _FakePlayerRepo()
      ..all.add(const Player(id: '1', name: 'Alice'));
    Player? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerPicker(repo: repo, onSelected: (p) => picked = p),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Neuer Spieler'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Bob');
    await tester.tap(find.text('Anlegen'));
    await tester.pumpAndSettle();
    expect(picked?.name, 'Bob');
    expect(repo.all.map((p) => p.name), ['Alice', 'Bob']);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    expect(picked?.name, 'Alice');
  });
}

class _UnusedDatabase implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// In-memory player store so the widget test avoids real database futures.
class _FakePlayerRepo extends LedgerRepository {
  _FakePlayerRepo() : super(_UnusedDatabase());
  final List<Player> all = [];

  @override
  Future<List<Player>> players({bool activeOnly = false}) async => activeOnly
      ? all.where((p) => !p.archived).toList()
      : List.of(all);

  @override
  Future<Player> createPlayer(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw const FormatException('Name fehlt');
    if (all.any(
      (p) => Player.normalized(p.name) == Player.normalized(trimmed),
    )) {
      throw FormatException('Spieler „$trimmed" existiert bereits');
    }
    final p = Player(id: '${all.length + 1}', name: trimmed);
    all.add(p);
    return p;
  }

  @override
  Future<Player> renamePlayer(String id, String name) async {
    final existing = all.firstWhere((p) => p.id == id);
    final trimmed = name.trim();
    if (all.any(
      (p) =>
          p.id != id && Player.normalized(p.name) == Player.normalized(trimmed),
    )) {
      throw FormatException('Spieler „$trimmed" existiert bereits');
    }
    final updated = Player(id: id, name: trimmed, archived: existing.archived);
    all[all.indexOf(existing)] = updated;
    return updated;
  }

  @override
  Future<void> setPlayerArchived(String id, bool archived) async {
    final existing = all.firstWhere((p) => p.id == id);
    all[all.indexOf(existing)] = Player(
      id: id,
      name: existing.name,
      archived: archived,
    );
  }
}
