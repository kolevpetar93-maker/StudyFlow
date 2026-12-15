import 'package:sqflite/sqflite.dart';

import 'app_database.dart';
import 'data_exception.dart';

/// Kaj aplikacija naredi s podatki gosta, ko se uporabnik prijavi.
enum GuestDataChoice {
  /// Ni česa vprašati: gost nima podatkov, račun jih že ima ali pa se je
  /// uporabnik na tej napravi že odločil.
  none,

  /// Gost ima podatke, račun na tej napravi še nobenih: vprašamo, ali jih
  /// prenesemo v račun.
  offerTransfer,
}

/// Lokalni uporabniki (gost in prijavljeni računi) ter prenos podatkov
/// gosta v račun (#22).
class UserRepository {
  final Database _db;
  final DateTime Function() _now;

  UserRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  int get _nowMs => _now().toUtc().millisecondsSinceEpoch;

  /// Ustvari vrstico za prijavljeni račun ali posodobi njegov e-naslov in
  /// ime. Brez vrstice tuji ključi ne dovolijo shranjevanja predmetov.
  Future<void> ensureUser({
    required String id,
    String? email,
    String? displayName,
  }) => guardDb(() async {
    if (id == guestUserId) {
      throw const ValidationException('Gost ni prijavljen uporabnik.');
    }
    await _db.transaction((txn) async {
      await txn.insert('users', {
        'id': id,
        'email': email,
        'display_name': displayName,
        'created_at': _nowMs,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      await txn.update(
        'users',
        {'email': email, 'display_name': displayName},
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  });

  /// Ali ima uporabnik shranjen vsaj en predmet ali učno sejo.
  Future<bool> hasData(String userId) => guardDb(() => _hasData(_db, userId));

  static Future<bool> _hasData(DatabaseExecutor db, String userId) async {
    final rows = await db.rawQuery(
      '''
      SELECT EXISTS (
        SELECT 1 FROM subjects WHERE user_id = ? AND deleted = 0
      ) OR EXISTS (
        SELECT 1 FROM study_sessions WHERE user_id = ? AND deleted = 0
      ) AS has_data''',
      [userId, userId],
    );
    return rows.first['has_data'] == 1;
  }

  /// Ali naj ob prijavi računa [userId] vprašamo o podatkih gosta.
  Future<GuestDataChoice> choiceOnLogin(String userId) => guardDb(() async {
    final rows = await _db.query(
      'users',
      columns: ['guest_data_decided'],
      where: 'id = ?',
      whereArgs: [userId],
    );
    if (rows.isEmpty) throw const NotFoundException('Uporabnik');
    if (rows.first['guest_data_decided'] == 1) return GuestDataChoice.none;
    if (!await _hasData(_db, guestUserId)) return GuestDataChoice.none;
    if (await _hasData(_db, userId)) {
      // Račun ima že svoje podatke; gostovih ne mešamo z njimi.
      await markDecided(userId);
      return GuestDataChoice.none;
    }
    return GuestDataChoice.offerTransfer;
  });

  /// Zapomni si odločitev, da uporabnika ne vprašamo znova.
  Future<void> markDecided(String userId) => guardDb(
    () => _db.update(
      'users',
      {'guest_data_decided': 1},
      where: 'id = ?',
      whereArgs: [userId],
    ),
  );

  /// Prenese predmete (z njihovimi nalogami) in učne seje gosta v račun
  /// [userId]. Vse se zgodi v eni transakciji: ali se prenese vse ali nič.
  /// Vrne število prenesenih predmetov.
  Future<int> transferGuestData(String userId) => guardDb(
    () => _db.transaction((txn) async {
      if (await _hasData(txn, userId)) {
        throw const ValidationException(
          'Račun ima na tej napravi že svoje podatke, zato podatkov gosta '
          'ne prenesemo.',
        );
      }
      final now = _nowMs;
      // Naloge so vezane na predmet, zato se prenesejo s predmeti.
      final subjects = await txn.update(
        'subjects',
        {'user_id': userId, 'updated_at': now},
        where: 'user_id = ?',
        whereArgs: [guestUserId],
      );
      // Za sinhronizacijo (#21) označimo tudi naloge kot spremenjene.
      await txn.rawUpdate(
        'UPDATE tasks SET updated_at = ? '
        'WHERE subject_id IN (SELECT id FROM subjects WHERE user_id = ?)',
        [now, userId],
      );
      await txn.update(
        'study_sessions',
        {'user_id': userId, 'updated_at': now},
        where: 'user_id = ?',
        whereArgs: [guestUserId],
      );
      await txn.update(
        'users',
        {'guest_data_decided': 1},
        where: 'id = ?',
        whereArgs: [userId],
      );
      return subjects;
    }),
  );
}
