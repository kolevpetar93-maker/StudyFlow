import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../models/user_settings.dart';
import '../services/database/data_exception.dart';
import 'data_providers.dart';

class SettingsStore {
  final Database db;
  SettingsStore(this.db);

  Future<UserSettings> load(String userId) => guardDb(() async {
    final rows = await db.query(
      'user_settings',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    return rows.isEmpty
        ? UserSettings(userId: userId, updatedAt: DateTime.now())
        : UserSettings.fromMap(rows.single);
  });

  Future<void> save(UserSettings settings) => guardDb(() async {
    await db.insert(
      'user_settings',
      settings.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  });
}

final settingsStoreProvider = Provider(
  (ref) => SettingsStore(ref.watch(databaseProvider)),
);
final settingsProvider = FutureProvider<UserSettings>(
  (ref) =>
      ref.watch(settingsStoreProvider).load(ref.watch(currentUserIdProvider)),
);
