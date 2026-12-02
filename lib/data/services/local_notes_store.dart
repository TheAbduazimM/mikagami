import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../domain/models/note.dart';
import '../../domain/models/note_folder.dart';

/// Контракт локального хранилища папок и заметок с изоляцией по аккаунтам.
abstract class LocalNotesStore {
  Future<void> init();

  // Файлы (заметки)
  Future<List<Note>> getActiveNotes({
    String? userId,
    String? query,
    String? folderId,
    bool onlyUnfiled = false,
  });
  Future<List<Note>> getUnownedActiveNotes();
  Future<Note?> getNoteById(String id);
  Future<List<Note>> getDirtyNotes({String? userId});
  Future<void> upsertNote(Note note);
  Future<void> upsertNotes(List<Note> notes);
  Future<void> clearFolderFromNotes(
    String folderId, {
    required DateTime updatedAt,
  });

  // Папки
  Future<List<NoteFolder>> getActiveFolders({String? userId});
  Future<List<NoteFolder>> getUnownedActiveFolders();
  Future<NoteFolder?> getFolderById(String id);
  Future<List<NoteFolder>> getDirtyFolders({String? userId});
  Future<void> upsertFolder(NoteFolder folder);
  Future<void> upsertFolders(List<NoteFolder> folders);

  // Метаданные синхронизации
  Future<DateTime?> getLastSyncedAt(String userId);
  Future<void> setLastSyncedAt(String userId, DateTime timestamp);
  Future<void> close();
}

/// Локальное хранилище на SQLite (Android: sqflite, Windows: sqflite_common_ffi).
class SqliteLocalNotesStore implements LocalNotesStore {
  SqliteLocalNotesStore({this.customDbPath});

  final String? customDbPath;
  Database? _db;

  static bool _ffiInitialized = false;

  static void ensureInitializedForDesktop() {
    if (_ffiInitialized) return;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    _ffiInitialized = true;
  }

  Database get _database {
    final db = _db;
    if (db == null) {
      throw StateError('SqliteLocalNotesStore.init() must be called first.');
    }
    return db;
  }

  @override
  Future<void> init() async {
    if (_db != null) return;
    ensureInitializedForDesktop();

    final String dbPath;
    if (customDbPath != null) {
      dbPath = customDbPath!;
    } else if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      final supportDir = await getApplicationSupportDirectory();
      await supportDir.create(recursive: true);
      dbPath = p.join(supportDir.path, 'sync_notes.db');
    } else {
      final databasesPath = await getDatabasesPath();
      dbPath = p.join(databasesPath, 'sync_notes.db');
    }

    _db = await openDatabase(
      dbPath,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE folders (
            id TEXT PRIMARY KEY,
            user_id TEXT,
            name TEXT NOT NULL DEFAULT 'Новая папка',
            color_hex TEXT NOT NULL DEFAULT '#4F46E5',
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted_at TEXT,
            is_dirty INTEGER NOT NULL DEFAULT 0
          )
        ''');

        await db.execute('''
          CREATE TABLE notes (
            id TEXT PRIMARY KEY,
            user_id TEXT,
            folder_id TEXT,
            title TEXT NOT NULL DEFAULT '',
            content TEXT NOT NULL DEFAULT '',
            is_pinned INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted_at TEXT,
            is_dirty INTEGER NOT NULL DEFAULT 0
          )
        ''');

        await db.execute('''
          CREATE INDEX idx_notes_active_sort
          ON notes (user_id, deleted_at, is_pinned DESC, updated_at DESC)
        ''');

        await db.execute('''
          CREATE INDEX idx_notes_folder
          ON notes (user_id, folder_id)
        ''');

        await db.execute('''
          CREATE TABLE sync_meta (
            meta_key TEXT PRIMARY KEY,
            meta_value TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS folders (
              id TEXT PRIMARY KEY,
              user_id TEXT,
              name TEXT NOT NULL DEFAULT 'Новая папка',
              color_hex TEXT NOT NULL DEFAULT '#4F46E5',
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL,
              deleted_at TEXT,
              is_dirty INTEGER NOT NULL DEFAULT 0
            )
          ''');

          final columns = await db.rawQuery('PRAGMA table_info(notes)');
          final hasFolderId = columns.any((c) => c['name'] == 'folder_id');
          if (!hasFolderId) {
            await db.execute('ALTER TABLE notes ADD COLUMN folder_id TEXT');
          }

          await db.execute('''
            CREATE INDEX IF NOT EXISTS idx_notes_folder
            ON notes (user_id, folder_id)
          ''');
        }
      },
    );
  }

  @override
  Future<List<Note>> getActiveNotes({
    String? userId,
    String? query,
    String? folderId,
    bool onlyUnfiled = false,
  }) async {
    final whereParts = <String>['deleted_at IS NULL'];
    final whereArgs = <Object?>[];

    if (userId == null) {
      whereParts.add('user_id IS NULL');
    } else {
      whereParts.add('user_id = ?');
      whereArgs.add(userId);
    }

    if (onlyUnfiled) {
      whereParts.add('folder_id IS NULL');
    } else if (folderId != null) {
      whereParts.add('folder_id = ?');
      whereArgs.add(folderId);
    }

    final trimmed = query?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      final pattern = '%$trimmed%';
      whereParts.add(
        '(title LIKE ? COLLATE NOCASE OR content LIKE ? COLLATE NOCASE)',
      );
      whereArgs
        ..add(pattern)
        ..add(pattern);
    }

    final rows = await _database.query(
      'notes',
      where: whereParts.join(' AND '),
      whereArgs: whereArgs,
      orderBy: 'is_pinned DESC, updated_at DESC',
    );
    return rows.map(Note.fromLocalMap).toList();
  }

  @override
  Future<List<Note>> getUnownedActiveNotes() async {
    final rows = await _database.query(
      'notes',
      where: 'user_id IS NULL AND deleted_at IS NULL',
    );
    return rows.map(Note.fromLocalMap).toList();
  }

  @override
  Future<Note?> getNoteById(String id) async {
    final rows = await _database.query(
      'notes',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Note.fromLocalMap(rows.first);
  }

  @override
  Future<List<Note>> getDirtyNotes({String? userId}) async {
    final where =
        userId == null ? 'is_dirty = 1 AND user_id IS NULL' : 'is_dirty = 1 AND user_id = ?';
    final rows = await _database.query(
      'notes',
      where: where,
      whereArgs: userId == null ? null : [userId],
      orderBy: 'updated_at ASC',
    );
    return rows.map(Note.fromLocalMap).toList();
  }

  @override
  Future<void> upsertNote(Note note) async {
    await _database.insert(
      'notes',
      note.toLocalMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> upsertNotes(List<Note> notes) async {
    if (notes.isEmpty) return;
    final batch = _database.batch();
    for (final note in notes) {
      batch.insert(
        'notes',
        note.toLocalMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> clearFolderFromNotes(
    String folderId, {
    required DateTime updatedAt,
  }) async {
    await _database.update(
      'notes',
      {
        'folder_id': null,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'is_dirty': 1,
      },
      where: 'folder_id = ? AND deleted_at IS NULL',
      whereArgs: [folderId],
    );
  }

  @override
  Future<List<NoteFolder>> getActiveFolders({String? userId}) async {
    final where = userId == null
        ? 'deleted_at IS NULL AND user_id IS NULL'
        : 'deleted_at IS NULL AND user_id = ?';
    final rows = await _database.query(
      'folders',
      where: where,
      whereArgs: userId == null ? null : [userId],
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(NoteFolder.fromLocalMap).toList();
  }

  @override
  Future<List<NoteFolder>> getUnownedActiveFolders() async {
    final rows = await _database.query(
      'folders',
      where: 'user_id IS NULL AND deleted_at IS NULL',
    );
    return rows.map(NoteFolder.fromLocalMap).toList();
  }

  @override
  Future<NoteFolder?> getFolderById(String id) async {
    final rows = await _database.query(
      'folders',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return NoteFolder.fromLocalMap(rows.first);
  }

  @override
  Future<List<NoteFolder>> getDirtyFolders({String? userId}) async {
    final where =
        userId == null ? 'is_dirty = 1 AND user_id IS NULL' : 'is_dirty = 1 AND user_id = ?';
    final rows = await _database.query(
      'folders',
      where: where,
      whereArgs: userId == null ? null : [userId],
      orderBy: 'updated_at ASC',
    );
    return rows.map(NoteFolder.fromLocalMap).toList();
  }

  @override
  Future<void> upsertFolder(NoteFolder folder) async {
    await _database.insert(
      'folders',
      folder.toLocalMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> upsertFolders(List<NoteFolder> folders) async {
    if (folders.isEmpty) return;
    final batch = _database.batch();
    for (final folder in folders) {
      batch.insert(
        'folders',
        folder.toLocalMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<DateTime?> getLastSyncedAt(String userId) async {
    final rows = await _database.query(
      'sync_meta',
      where: 'meta_key = ?',
      whereArgs: ['last_synced_at_$userId'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final raw = rows.first['meta_value'] as String?;
    return raw == null ? null : DateTime.tryParse(raw)?.toUtc();
  }

  @override
  Future<void> setLastSyncedAt(String userId, DateTime timestamp) async {
    await _database.insert(
      'sync_meta',
      {
        'meta_key': 'last_synced_at_$userId',
        'meta_value': timestamp.toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
