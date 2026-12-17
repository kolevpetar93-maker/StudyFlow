import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studyflow/services/database/app_database.dart';
import 'package:studyflow/services/database/material_repository.dart';
import 'package:studyflow/services/database/subject_repository.dart';

void main() {
  sqfliteFfiInit();

  test('Po ponovnem odprtju baze ostane le ohranjeni zapisek', () async {
    final dir = await Directory.systemTemp.createTemp('studyflow_notes');
    addTearDown(() => dir.delete(recursive: true));
    final path = p.join(dir.path, 'notes.db');
    Future<Database> open() =>
        AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final db = await open();
    try {
      final subject = await SubjectRepository(db)
          .create(userId: guestUserId, name: 'SQL', color: 0xff112233);
      final notes = MaterialRepository(db, guestUserId);
      await notes.add(subject.id, 'Vaje', 'Prvi zapisek');
      await notes.add(subject.id, 'Vaje', 'Drugi zapisek');
      final first = (await notes.list()).singleWhere(
        (note) => note.body == 'Prvi zapisek',
      );
      await notes.remove(first.id);
    } finally {
      await db.close();
    }
    final reopened = await open();
    addTearDown(reopened.close);
    final remaining = (await MaterialRepository(
      reopened,
      guestUserId,
    ).list()).single;
    expect(remaining.title, 'Vaje');
    expect(remaining.body, 'Drugi zapisek');
    expect(
      remaining.subjectId,
      (await SubjectRepository(reopened).getSubjects(guestUserId)).single.id,
    );
  });

  for (final (source, version, prototype) in [
    ('main v5', 5, false),
    ('prototip v5', 5, true),
    ('prototip v6', 6, true),
    ('skupna baza v7', 7, false),
    ('prototip po prehodu na v7', 7, true),
  ]) {
    test('Nadgradnja ohrani podatke ($source)', () async {
      final dir = await Directory.systemTemp.createTemp('studyflow_gradiva');
      addTearDown(() => dir.delete(recursive: true));
      final path = p.join(dir.path, 'test.db');
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: version,
          onCreate: (db, _) async {
            for (final sql in [
              ...AppDatabase.schemaV1,
              for (var v = 2; v <= 4; v++) ...AppDatabase.migrations[v]!,
              if (!prototype || version == 7) ...AppDatabase.migrations[5]!,
              if (prototype || version == 7) ...AppDatabase.migrations[6]!,
            ]) {
              await db.execute(sql);
            }
            await db.insert('users', {'id': guestUserId, 'created_at': 0});
            await db.insert('subjects', {
              'id': 's',
              'name': 'SQL',
              'user_id': guestUserId,
              'color': 0,
              'created_at': 0,
              'updated_at': 0,
            });
            if (prototype) {
              if (version >= 6) {
                await db.execute(
                  'ALTER TABLE materials ADD COLUMN file_key TEXT',
                );
              }
              await db.insert('materials', {
                'subject_id': 's',
                'title': 'Vaje',
                'body': 'Zapisi',
                if (version >= 6) 'file_key': 'vaje.pdf',
              });
            } else {
              await db.insert('quiz_results', {
                'id': 'q',
                'user_id': guestUserId,
                'title': 'SQL',
                'score': 2,
                'total': 3,
                'finished': 0,
              });
            }
          },
        ),
      );
      await old.close();
      final db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      addTearDown(db.close);
      expect((await db.query('subjects')).single['name'], 'SQL');
      final results = await db.query('quiz_results');
      final repo = MaterialRepository(db, guestUserId);
      if (prototype) {
        expect(results, isEmpty);
        expect((await repo.list()).single.body, 'Zapisi');
        if (version >= 6) {
          expect((await db.query('materials')).single['file_key'], 'vaje.pdf');
        }
      } else {
        expect(results.single['score'], 2);
      }
      await repo.add('s', 'Novo', 'Vsebina', fileKey: 'nova.pdf');
      expect((await repo.list()).first.fileKey, 'nova.pdf');
      expect((await repo.list()).first.title, 'Novo');
    });
  }
}
