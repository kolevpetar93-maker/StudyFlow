import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import 'remote_store.dart';

/// Lokalna tabela in ustrezna zbirka v Firestore. Vrstni red je pomemben:
/// predmeti pred nalogami pred sejami, da tuji ključi obstajajo.
class SyncTable {
  final String table;
  final String collection;

  /// Pogoj, ki izbere vrstice uporabnika (naloge nimajo user_id).
  final String ownerWhere;
  const SyncTable(this.table, this.collection, this.ownerWhere);
}

const syncTables = [
  SyncTable('subjects', 'subjects', 'user_id = ?'),
  SyncTable(
    'tasks',
    'tasks',
    'subject_id IN (SELECT id FROM subjects WHERE user_id = ?)',
  ),
  SyncTable('study_sessions', 'sessions', 'user_id = ?'),
];

/// Rezultat ene sinhronizacije.
class SyncResult {
  final int pushed;
  final int pulled;

  /// Prenesene vrstice, ki so imele lokalno novejšo različico.
  final int keptLocal;
  const SyncResult({
    required this.pushed,
    required this.pulled,
    required this.keptLocal,
  });
}

/// Dvosmerna sinhronizacija lokalne baze SQLite s Firestore (#21).
///
/// 1. **Prenos (pull):** iz Firestore vzamemo vse, kar je strežnik
///    spremenil po zadnjem prenosu. Spor rešimo po pravilu »novejša
///    sprememba velja« (`updated_at`): lokalna novejša sprememba ostane
///    in se pošlje v naslednjem koraku.
/// 2. **Pošiljanje (push):** pošljemo vse vrstice, pri katerih se
///    `synced_at` ne ujema z `updated_at` (»ni sinhronizirano«).
///
/// Najprej prenašamo, da ne prepišemo novejše spremembe z druge naprave.
/// Če povezava med sinhronizacijo pade, oznake ostanejo in se spremembe
/// pošljejo ob naslednjem poskusu.
class SyncService {
  final Database _db;
  final RemoteStore _remote;
  final DateTime Function() _now;

  SyncService(this._db, this._remote, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  Future<SyncResult> sync(String uid) async {
    if (uid == guestUserId) {
      throw const SyncException('Gostujoči podatki se ne sinhronizirajo.');
    }
    final pull = await _pull(uid);
    final pushed = await _push(uid);
    await _db.insert('sync_state', {
      'user_id': uid,
      'last_pulled': pull.lastPulled,
      'last_synced_at': _now().toUtc().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return SyncResult(
      pushed: pushed,
      pulled: pull.applied,
      keptLocal: pull.keptLocal,
    );
  }

  /// Število lokalnih sprememb, ki še niso v Firestore.
  Future<int> pendingChanges(String uid) async {
    var count = 0;
    for (final t in syncTables) {
      final rows = await _db.rawQuery(
        'SELECT COUNT(*) AS n FROM ${t.table} '
        'WHERE ${t.ownerWhere} AND $_dirty',
        [uid],
      );
      count += rows.first['n']! as int;
    }
    return count;
  }

  /// Čas zadnje uspešne sinhronizacije ali null.
  Future<DateTime?> lastSyncedAt(String uid) async {
    final rows = await _db.query(
      'sync_state',
      columns: ['last_synced_at'],
      where: 'user_id = ?',
      whereArgs: [uid],
    );
    final ms = rows.isEmpty ? null : rows.first['last_synced_at'] as int?;
    return ms == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toLocal();
  }

  static const _dirty = '(synced_at IS NULL OR synced_at <> updated_at)';

  Future<int> _push(String uid) async {
    var pushed = 0;
    for (final t in syncTables) {
      final rows = await _db.query(
        t.table,
        where: '${t.ownerWhere} AND $_dirty',
        whereArgs: [uid],
      );
      if (rows.isEmpty) continue;
      final payload = [
        for (final row in rows)
          Map<String, Object?>.of(row)..remove('synced_at'),
      ];
      await _remote.push(uid, t.collection, payload);
      // Označimo le različico, ki smo jo poslali. Če se je vrstica medtem
      // spremenila, ima drug updated_at in ostane nesinhronizirana.
      final batch = _db.batch();
      for (final row in rows) {
        batch.rawUpdate(
          'UPDATE ${t.table} SET synced_at = updated_at '
          'WHERE id = ? AND updated_at = ?',
          [row['id'], row['updated_at']],
        );
      }
      await batch.commit(noResult: true);
      pushed += rows.length;
    }
    return pushed;
  }

  Future<({int lastPulled, int applied, int keptLocal})> _pull(
    String uid,
  ) async {
    final state = await _db.query(
      'sync_state',
      where: 'user_id = ?',
      whereArgs: [uid],
    );
    final since = state.isEmpty ? 0 : state.first['last_pulled']! as int;

    // Najprej preberemo vse zbirke, nato jih zapišemo v eni transakciji:
    // če povezava pade, se lokalno ne spremeni nič.
    final incoming = <SyncTable, List<Map<String, Object?>>>{};
    var lastPulled = since;
    for (final t in syncTables) {
      final rows = await _remote.pull(uid, t.collection, since);
      incoming[t] = rows;
      for (final row in rows) {
        final server = row[serverUpdatedField]! as int;
        if (server > lastPulled) lastPulled = server;
      }
    }

    var applied = 0;
    var keptLocal = 0;
    await _db.transaction((txn) async {
      for (final t in syncTables) {
        for (final remote in incoming[t]!) {
          final result = await _apply(txn, t, uid, remote);
          if (result == _Apply.applied) applied++;
          if (result == _Apply.keptLocal) keptLocal++;
        }
      }
    });
    return (lastPulled: lastPulled, applied: applied, keptLocal: keptLocal);
  }

  Future<_Apply> _apply(
    Transaction txn,
    SyncTable t,
    String uid,
    Map<String, Object?> remote,
  ) async {
    final row = Map<String, Object?>.of(remote)..remove(serverUpdatedField);
    final id = row['id']! as String;
    final remoteUpdated = row['updated_at']! as int;

    final local = await txn.query(
      t.table,
      columns: ['updated_at', 'synced_at'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (local.isNotEmpty) {
      final localUpdated = local.first['updated_at']! as int;
      final localDirty = local.first['synced_at'] != localUpdated;
      // Novejša sprememba velja. Lokalna novejša ostane in gre v push.
      if (localDirty && localUpdated > remoteUpdated) return _Apply.keptLocal;
      if (!localDirty && localUpdated == remoteUpdated) return _Apply.same;
    }

    row['synced_at'] = remoteUpdated;
    if (t.table == 'subjects') {
      row['user_id'] = uid;
      await _avoidDuplicateName(txn, uid, row);
    }
    // Ne INSERT OR REPLACE: ta vrstico najprej izbriše, tuji ključi pa bi
    // s predmetom izbrisali tudi njegove naloge in seje.
    if (local.isEmpty) {
      await txn.insert(t.table, row);
    } else {
      await txn.update(t.table, row, where: 'id = ?', whereArgs: [id]);
    }
    return _Apply.applied;
  }

  /// Če ima uporabnik lokalno drug predmet z istim imenom (npr. na dveh
  /// napravah ustvarjen brez povezave), prenesenemu dodamo številko,
  /// da ne izgubimo nobenega. Preimenovanje se ob naslednjem pošiljanju
  /// prenese tudi v Firestore.
  Future<void> _avoidDuplicateName(
    Transaction txn,
    String uid,
    Map<String, Object?> row,
  ) async {
    if (row['deleted'] == 1) return;
    final base = row['name']! as String;
    var name = base;
    for (var n = 2; ; n++) {
      final clash = await txn.query(
        'subjects',
        columns: ['id'],
        where:
            'user_id = ? AND name = ? COLLATE NOCASE AND deleted = 0 '
            'AND id <> ?',
        whereArgs: [uid, name, row['id']],
      );
      if (clash.isEmpty) break;
      name = '$base ($n)';
    }
    if (name != base) {
      row['name'] = name;
      // Spremenjeno ime še ni v Firestore, zato vrstica ostane
      // nesinhronizirana.
      row['updated_at'] = _now().toUtc().millisecondsSinceEpoch;
    }
  }
}

enum _Apply { applied, same, keptLocal }
