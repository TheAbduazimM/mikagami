import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/note.dart';
import '../../domain/models/note_folder.dart';

/// Контракт облачного сервиса синхронизации папок и заметок.
abstract class RemoteNotesService {
  Future<void> upsertFolders(String userId, List<NoteFolder> folders);
  Future<List<NoteFolder>> fetchFolders(String userId, {DateTime? since});
  Stream<NoteFolder> watchFolderChanges(String userId);

  Future<void> upsertNotes(String userId, List<Note> notes);
  Future<List<Note>> fetchNotes(String userId, {DateTime? since});
  Stream<Note> watchRemoteChanges(String userId);
}

/// Реализация облачного хранилища через Supabase Postgres + Realtime.
class SupabaseNotesService implements RemoteNotesService {
  SupabaseNotesService(this._client);

  final SupabaseClient _client;

  static const String _foldersTable = 'folders';
  static const String _notesTable = 'notes';

  @override
  Future<void> upsertFolders(String userId, List<NoteFolder> folders) async {
    if (folders.isEmpty) return;
    final payload = folders.map((f) => f.toRemoteJson(userId)).toList();
    await _client.from(_foldersTable).upsert(payload, onConflict: 'id');
  }

  @override
  Future<List<NoteFolder>> fetchFolders(
    String userId, {
    DateTime? since,
  }) async {
    var query = _client.from(_foldersTable).select().eq('user_id', userId);
    if (since != null) {
      final safeSince = since.toUtc().subtract(const Duration(seconds: 2));
      query = query.gte('updated_at', safeSince.toIso8601String());
    }
    final data = await query.order('updated_at', ascending: true);
    return (data as List<dynamic>)
        .map((row) => NoteFolder.fromRemoteJson(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Stream<NoteFolder> watchFolderChanges(String userId) {
    final controller = StreamController<NoteFolder>.broadcast();
    RealtimeChannel? channel;

    controller.onListen = () {
      channel = _client
          .channel('public:folders:$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: _foldersTable,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (payload) {
              final record = payload.newRecord;
              if (record.isEmpty || record['id'] == null) return;
              try {
                controller.add(NoteFolder.fromRemoteJson(record));
              } catch (_) {
                // Игнорируем неполные системные события
              }
            },
          )
          .subscribe();
    };

    controller.onCancel = () async {
      final active = channel;
      channel = null;
      if (active != null) {
        await _client.removeChannel(active);
      }
    };

    return controller.stream;
  }

  @override
  Future<void> upsertNotes(String userId, List<Note> notes) async {
    if (notes.isEmpty) return;
    final payload = notes.map((note) => note.toRemoteJson(userId)).toList();
    await _client.from(_notesTable).upsert(payload, onConflict: 'id');
  }

  @override
  Future<List<Note>> fetchNotes(String userId, {DateTime? since}) async {
    var query = _client.from(_notesTable).select().eq('user_id', userId);

    if (since != null) {
      final safeSince = since.toUtc().subtract(const Duration(seconds: 2));
      query = query.gte('updated_at', safeSince.toIso8601String());
    }

    final data = await query.order('updated_at', ascending: true);
    return (data as List<dynamic>)
        .map((row) => Note.fromRemoteJson(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Stream<Note> watchRemoteChanges(String userId) {
    final controller = StreamController<Note>.broadcast();
    RealtimeChannel? channel;

    controller.onListen = () {
      channel = _client
          .channel('public:notes:$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: _notesTable,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (payload) {
              final record = payload.newRecord;
              if (record.isEmpty || record['id'] == null) return;
              try {
                controller.add(Note.fromRemoteJson(record));
              } catch (_) {
                // Игнорируем неполные системные события
              }
            },
          )
          .subscribe();
    };

    controller.onCancel = () async {
      final active = channel;
      channel = null;
      if (active != null) {
        await _client.removeChannel(active);
      }
    };

    return controller.stream;
  }
}
