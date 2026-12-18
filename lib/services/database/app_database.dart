import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Uporabnik, ki uporablja aplikacijo brez prijave (gostujoči način).
/// Po prijavi se podatki zapisujejo pod Firebase uid (#22).
const guestUserId = 'guest';

/// Odpre lokalno bazo SQLite in ustvari tabele po ER diagramu.
///
/// Shema ima različico [version]. Ko spremenimo tabele (npr. za
/// sinhronizacijo v #21), povečamo različico in dodamo korak v [_upgrade],
/// da obstoječi uporabniki ne izgubijo podatkov.
class AppDatabase {
  static const version = 9;
  static const fileName = 'studyflow.db';

  /// Odpre bazo na napravi. [factory] in [path] zamenjamo v testih
  /// (baza v pomnilniku prek sqflite_common_ffi).
  static Future<Database> open({DatabaseFactory? factory, String? path}) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await dbFactory.getDatabasesPath(), fileName);
    return dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: version,
        // SQLite ima tuje ključe privzeto izklopljene.
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _create,
        onUpgrade: _upgrade,
      ),
    );
  }

  static Future<void> _create(Database db, int version) async {
    final batch = db.batch();
    for (final statement in schemaV1) {
      batch.execute(statement);
    }
    // Nova baza dobi tudi vse kasnejše spremembe sheme.
    for (var v = 2; v <= version; v++) {
      for (final statement in migrations[v]!) {
        batch.execute(statement);
      }
    }
    batch.insert('users', {
      'id': guestUserId,
      'email': null,
      'display_name': 'Gost',
      'created_at': DateTime.now().toUtc().millisecondsSinceEpoch,
    });
    await batch.commit(noResult: true);
  }

  /// Obstoječa baza na napravi izvede le korake, ki jih še nima, zato
  /// uporabnik ob posodobitvi aplikacije ne izgubi podatkov.
  static Future<void> _upgrade(Database db, int from, int to) async {
    // sqflite izvede celotno nadgradnjo v eni transakciji.
    for (var v = from + 1; v <= to; v++) {
      if (v == 9) await _upgradeLegacyMaterials(db);
      for (final statement in migrations[v]!) {
        await db.execute(statement);
      }
    }
  }

  /// Prototipi v5–v8 so imeli številske ključe in izbirni file_key.
  /// Stari id ohranja vrstni red, nobena druga tabela se nanj ne sklicuje.
  static Future<void> _upgradeLegacyMaterials(Database db) async {
    final columns = await db.rawQuery('PRAGMA table_info(materials)');
    if (columns.any((c) => c['name'] == 'deleted')) return;
    final hasFile = columns.any((c) => c['name'] == 'file_key');
    await db.execute('ALTER TABLE materials RENAME TO materials_legacy');
    await db.execute('DROP INDEX IF EXISTS idx_materials_subject');
    for (final sql in migrations[6]!) {
      await db.execute(sql);
    }
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final rows = await db.rawQuery('''
      SELECT m.*, s.deleted AS subject_deleted
      FROM materials_legacy m LEFT JOIN subjects s ON s.id = m.subject_id
      ORDER BY m.id
    ''');
    final batch = db.batch();
    for (final row in rows) {
      batch.insert('materials', {
        'id': const Uuid().v4(),
        'subject_id': row['subject_id'],
        'title': row['title'],
        'body': row['body'],
        if (hasFile) 'file_key': row['file_key'],
        'created_at': now,
        'updated_at': now,
        'deleted': row['subject_deleted'],
      });
    }
    await batch.commit(noResult: true);
    await db.execute('DROP TABLE materials_legacy');
  }

  /// Spremembe sheme po različicah (ključ je nova različica).
  static const migrations = <int, List<String>>{
    // #22: ali se je uporabnik ob prvi prijavi na tej napravi že odločil,
    // ali prevzame podatke gosta. Vprašamo ga le enkrat.
    2: [
      'ALTER TABLE users ADD COLUMN guest_data_decided INTEGER NOT NULL '
          'DEFAULT 0 CHECK (guest_data_decided IN (0, 1))',
    ],
    // #21: sinhronizacija s Cloud Firestore. Zapis ni sinhroniziran,
    // dokler se synced_at ne ujema z updated_at. sync_state hrani, do
    // katerega strežniškega časa smo že prenesli spremembe.
    3: [
      'ALTER TABLE subjects ADD COLUMN synced_at INTEGER',
      'ALTER TABLE tasks ADD COLUMN synced_at INTEGER',
      'ALTER TABLE study_sessions ADD COLUMN synced_at INTEGER',
      '''
      CREATE TABLE sync_state (
        user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
        last_pulled INTEGER NOT NULL DEFAULT 0,
        last_synced_at INTEGER
      )''',
    ],
    4: [
      '''
      CREATE TABLE user_settings (
        user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
        availability TEXT NOT NULL,
        focus_minutes INTEGER NOT NULL CHECK (focus_minutes BETWEEN 1 AND 180),
        break_minutes INTEGER NOT NULL CHECK (break_minutes BETWEEN 1 AND 60),
        reminders_enabled INTEGER NOT NULL CHECK (reminders_enabled IN (0,1)),
        calendar_id TEXT,
        updated_at INTEGER NOT NULL
      )''',
    ],
    5: _quizSchema,
    6: [
      '''
      CREATE TABLE IF NOT EXISTS materials (
        id TEXT PRIMARY KEY NOT NULL,
        subject_id TEXT NOT NULL REFERENCES subjects(id) ON DELETE CASCADE,
        title TEXT NOT NULL CHECK(length(trim(title)) > 0),
        body TEXT NOT NULL CHECK(length(trim(body)) > 0),
        file_key TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        synced_at INTEGER,
        deleted INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0, 1))
      )''',
      'CREATE INDEX IF NOT EXISTS idx_materials_subject ON materials(subject_id)',
    ],
    // Prototip v5/v6 je že imel gradiva, a še ni imel rezultatov kvizov.
    // IF NOT EXISTS ohrani tako podatke iz main kot priloge prototipa.
    7: _quizSchema,
    // V8 je uvedla file_key, ki je zdaj že v shemi v6.
    8: [],
    // Velja tudi za izbris predmeta, ki ga prejmemo iz Firestore.
    9: [
      '''
      CREATE TRIGGER mark_materials_deleted
      AFTER UPDATE OF deleted ON subjects
      WHEN OLD.deleted = 0 AND NEW.deleted = 1
      BEGIN
        UPDATE materials
        SET deleted = 1, updated_at = NEW.updated_at, synced_at = NULL
        WHERE subject_id = NEW.id AND deleted = 0;
      END''',
    ],
  };

  static const _quizSchema = [
    '''
      CREATE TABLE IF NOT EXISTS quiz_results (
        id TEXT NOT NULL, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        title TEXT NOT NULL, score INTEGER NOT NULL CHECK (score>=0 AND score<=total),
        total INTEGER NOT NULL CHECK (total>0), finished INTEGER NOT NULL,
        PRIMARY KEY (user_id,id)
      )''',
    'CREATE INDEX IF NOT EXISTS idx_quiz_history ON quiz_results(user_id, finished DESC)',
  ];

  /// Tabele različice 1. Imena stolpcev se ujemajo s toMap() v modelih.
  static const schemaV1 = [
    '''
    CREATE TABLE users (
      id TEXT PRIMARY KEY,
      email TEXT,
      display_name TEXT,
      created_at INTEGER NOT NULL
    )''',
    '''
    CREATE TABLE subjects (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      name TEXT NOT NULL CHECK (length(trim(name)) > 0),
      description TEXT,
      color INTEGER NOT NULL,
      archived INTEGER NOT NULL DEFAULT 0 CHECK (archived IN (0, 1)),
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      deleted INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0, 1))
    )''',
    // Ime predmeta je unikatno za uporabnika (ne glede na velike črke),
    // izbrisani predmeti pa ime sprostijo.
    '''
    CREATE UNIQUE INDEX idx_subjects_user_name
      ON subjects (user_id, name COLLATE NOCASE) WHERE deleted = 0''',
    '''
    CREATE TABLE tasks (
      id TEXT PRIMARY KEY,
      subject_id TEXT NOT NULL REFERENCES subjects(id) ON DELETE CASCADE,
      title TEXT NOT NULL CHECK (length(trim(title)) > 0),
      type TEXT NOT NULL CHECK (type IN ('naloga', 'izpit', 'kolokvij')),
      due_at INTEGER NOT NULL,
      priority INTEGER NOT NULL CHECK (priority BETWEEN 1 AND 3),
      difficulty TEXT NOT NULL
        CHECK (difficulty IN ('nizka', 'srednja', 'visoka')),
      estimated_minutes INTEGER NOT NULL CHECK (estimated_minutes >= 0),
      suggested_minutes INTEGER,
      actual_minutes INTEGER NOT NULL DEFAULT 0 CHECK (actual_minutes >= 0),
      status TEXT NOT NULL
        CHECK (status IN ('ni_zaceto', 'v_teku', 'opravljeno')),
      completed_at INTEGER,
      updated_at INTEGER NOT NULL,
      deleted INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0, 1))
    )''',
    'CREATE INDEX idx_tasks_subject ON tasks (subject_id)',
    '''
    CREATE TABLE study_sessions (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      task_id TEXT REFERENCES tasks(id) ON DELETE CASCADE,
      planned_start INTEGER NOT NULL,
      planned_minutes INTEGER NOT NULL CHECK (planned_minutes > 0),
      locked INTEGER NOT NULL DEFAULT 0 CHECK (locked IN (0, 1)),
      active_minutes INTEGER NOT NULL DEFAULT 0 CHECK (active_minutes >= 0),
      state TEXT NOT NULL
        CHECK (state IN ('nacrtovana', 'izvedena', 'izpuscena')),
      updated_at INTEGER NOT NULL,
      deleted INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0, 1))
    )''',
    'CREATE INDEX idx_sessions_task ON study_sessions (task_id)',
    'CREATE INDEX idx_sessions_user_start '
        'ON study_sessions (user_id, planned_start)',
  ];
}
