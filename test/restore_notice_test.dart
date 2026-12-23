import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:felt_ledger/device_services.dart';
import 'package:felt_ledger/import_screen.dart';
import 'package:felt_ledger/repository.dart';

/// Stub database for the import screen's restore flow: answers the
/// migration_archive reads and records the destructive writes of
/// restoreSnapshot. Real SQLite futures never complete inside the
/// fake-async zone, so the widget test exercises the real screen callback
/// against this stub; the transaction semantics themselves are covered by
/// test/import_test.dart on a real database.
class _RestoreDb implements Database, Transaction {
  _RestoreDb(this.rows);

  final List<Map<String, Object?>> rows;
  final deleted = <String>[];
  final inserted = <String>[];
  final updated = <String>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    if (table != 'migration_archive') return [];
    if (where == 'id=?') {
      return rows.where((r) => r['id'] == whereArgs!.single).toList();
    }
    return rows;
  }

  @override
  Future<int> delete(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    deleted.add(table);
    return 0;
  }

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    inserted.add(table);
    return 1;
  }

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    updated.add(table);
    return 1;
  }

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) async => action(this);
}

/// One archived import row with an empty pre-import snapshot, ready for the
/// restore action.
Map<String, Object?> archiveRow() => {
  'id': 'h1',
  'payload': const <int>[],
  'metadata': jsonEncode({
    'status': 'imported',
    'createdAt': '2026-01-01T10:00',
    'sourceId': 'src-1',
    'sourceName': 'Fixture',
    'count': 1,
    'effect': -250000,
    'currency': 'EUR',
    'records': <Map<String, dynamic>>[],
    'definitions': <Map<String, dynamic>>[],
    'snapshot': {
      'definitions': <Map<String, Object?>>[],
      'entries': <Map<String, Object?>>[],
      'state': <Map<String, Object?>>[],
    },
    'priorStatuses': <String, String>{},
  }),
};

void main() {
  /// The busy indicator animates continuously while the confirm dialog is
  /// open, so pumpAndSettle would never settle; advance bounded spans
  /// instead (same pattern as review_fixes_test's _settle).
  Future<void> restoreViaUi(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Sicherungsstand wiederherstellen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sicherungsstand wiederherstellen'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Gesamten Sicherungsstand wiederherstellen?'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Bestätigen'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets(
    'restore keeps the success notice and warns when the reminder cancel fails',
    (tester) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = _RestoreDb([archiveRow()]);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(DeviceServices.channel, (call) async {
            if (call.method == 'cancelReminder') {
              throw PlatformException(code: 'reminder-failed');
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(DeviceServices.channel, null);
      });
      await tester.pumpWidget(
        MaterialApp(home: ImportScreen(repo: LedgerRepository(db))),
      );
      await tester.pumpAndSettle();
      await restoreViaUi(tester);
      // The committed restore survives the reminder failure: success stays
      // visible, the warning joins the notice, and no error block appears.
      expect(
        find.text(
          'Sicherungsstand wiederhergestellt. Erinnerung konnte nicht abgestellt werden.',
        ),
        findsOneWidget,
      );
      expect(find.byType(SelectableText), findsNothing);
      // The restore really ran: all local facts were cleared and the archive
      // entry was marked.
      expect(db.deleted, ['entries', 'definitions', 'state']);
      expect(db.updated, ['migration_archive']);
    },
  );

  testWidgets(
    'restore keeps the plain success notice when the reminder cancel succeeds',
    (tester) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = _RestoreDb([archiveRow()]);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(DeviceServices.channel, (call) async {
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(DeviceServices.channel, null);
      });
      await tester.pumpWidget(
        MaterialApp(home: ImportScreen(repo: LedgerRepository(db))),
      );
      await tester.pumpAndSettle();
      await restoreViaUi(tester);
      expect(find.text('Sicherungsstand wiederhergestellt.'), findsOneWidget);
      expect(find.textContaining('Erinnerung'), findsNothing);
      expect(find.byType(SelectableText), findsNothing);
      expect(db.deleted, ['entries', 'definitions', 'state']);
      expect(db.updated, ['migration_archive']);
    },
  );
}