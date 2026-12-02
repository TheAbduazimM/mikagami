import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sync_notes/data/repositories/notes_repository.dart';
import 'package:sync_notes/data/services/auth_service.dart';
import 'package:sync_notes/data/services/local_notes_store.dart';
import 'package:sync_notes/data/services/remote_notes_service.dart';
import 'package:sync_notes/domain/models/note.dart';
import 'package:sync_notes/domain/models/note_folder.dart';
import 'package:sync_notes/domain/models/sync_status.dart';

class InMemoryLocalNotesStore implements LocalNotesStore {
  final Map<String, Note> _notes = {};
  final Map<String, NoteFolder> _folders = {};
  final Map<String, DateTime> _lastSynced = {};

  @override
  Future<void> init() async {}

  @override
  Future<List<Note>> getActiveNotes({
    String? userId,
    String? query,
    String? folderId,
    bool onlyUnfiled = false,
  }) async {
    final trimmed = query?.trim().toLowerCase() ?? '';
    final active = _notes.values.where((n) {
      if (n.isDeleted) return false;
      if (userId == null ? n.userId != null : n.userId != userId) return false;
      if (onlyUnfiled && n.folderId != null) return false;
      if (!onlyUnfiled && folderId != null && n.folderId != folderId) {
        return false;
      }
      if (trimmed.isEmpty) return true;
      return n.title.toLowerCase().contains(trimmed) ||
          n.content.toLowerCase().contains(trimmed);
    }).toList();

    active.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return active;
  }

  @override
  Future<List<Note>> getUnownedActiveNotes() async =>
      _notes.values.where((n) => n.userId == null && !n.isDeleted).toList();

  @override
  Future<Note?> getNoteById(String id) async => _notes[id];

  @override
  Future<List<Note>> getDirtyNotes({String? userId}) async =>
      _notes.values
          .where(
            (n) =>
                n.isDirty &&
                (userId == null ? n.userId == null : n.userId == userId),
          )
          .toList();

  @override
  Future<void> upsertNote(Note note) async {
    _notes[note.id] = note;
  }

  @override
  Future<void> upsertNotes(List<Note> notes) async {
    for (final note in notes) {
      _notes[note.id] = note;
    }
  }

  @override
  Future<void> clearFolderFromNotes(
    String folderId, {
    required DateTime updatedAt,
  }) async {
    for (final entry in _notes.entries.toList()) {
      final note = entry.value;
      if (note.folderId == folderId && !note.isDeleted) {
        _notes[entry.key] = note.copyWith(
          clearFolderId: true,
          updatedAt: updatedAt,
          isDirty: true,
        );
      }
    }
  }

  @override
  Future<List<NoteFolder>> getActiveFolders({String? userId}) async {
    final active = _folders.values.where((f) {
      if (f.isDeleted) return false;
      return userId == null ? f.userId == null : f.userId == userId;
    }).toList();
    active.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return active;
  }

  @override
  Future<List<NoteFolder>> getUnownedActiveFolders() async =>
      _folders.values.where((f) => f.userId == null && !f.isDeleted).toList();

  @override
  Future<NoteFolder?> getFolderById(String id) async => _folders[id];

  @override
  Future<List<NoteFolder>> getDirtyFolders({String? userId}) async =>
      _folders.values
          .where(
            (f) =>
                f.isDirty &&
                (userId == null ? f.userId == null : f.userId == userId),
          )
          .toList();

  @override
  Future<void> upsertFolder(NoteFolder folder) async {
    _folders[folder.id] = folder;
  }

  @override
  Future<void> upsertFolders(List<NoteFolder> folders) async {
    for (final folder in folders) {
      _folders[folder.id] = folder;
    }
  }

  @override
  Future<DateTime?> getLastSyncedAt(String userId) async => _lastSynced[userId];

  @override
  Future<void> setLastSyncedAt(String userId, DateTime timestamp) async {
    _lastSynced[userId] = timestamp;
  }

  @override
  Future<void> close() async {}
}

class FakeRemoteNotesService implements RemoteNotesService {
  final Map<String, Note> serverNotes = {};
  final Map<String, NoteFolder> serverFolders = {};
  final StreamController<Note> realtimeController =
      StreamController<Note>.broadcast();
  final StreamController<NoteFolder> folderRealtimeController =
      StreamController<NoteFolder>.broadcast();
  bool shouldFail = false;

  @override
  Future<void> upsertFolders(String userId, List<NoteFolder> folders) async {
    if (shouldFail) throw Exception('Network error');
    for (final folder in folders) {
      serverFolders[folder.id] = folder.copyWith(userId: userId, isDirty: false);
    }
  }

  @override
  Future<List<NoteFolder>> fetchFolders(
    String userId, {
    DateTime? since,
  }) async {
    if (shouldFail) throw Exception('Network error');
    return serverFolders.values.where((folder) {
      if (folder.userId != userId) return false;
      if (since == null) return true;
      return !folder.updatedAt.isBefore(
        since.subtract(const Duration(seconds: 2)),
      );
    }).toList();
  }

  @override
  Stream<NoteFolder> watchFolderChanges(String userId) =>
      folderRealtimeController.stream;

  @override
  Future<void> upsertNotes(String userId, List<Note> notes) async {
    if (shouldFail) throw Exception('Network error');
    for (final note in notes) {
      serverNotes[note.id] = note.copyWith(userId: userId, isDirty: false);
    }
  }

  @override
  Future<List<Note>> fetchNotes(String userId, {DateTime? since}) async {
    if (shouldFail) throw Exception('Network error');
    return serverNotes.values.where((note) {
      if (note.userId != userId) return false;
      if (since == null) return true;
      return !note.updatedAt.isBefore(
        since.subtract(const Duration(seconds: 2)),
      );
    }).toList();
  }

  @override
  Stream<Note> watchRemoteChanges(String userId) => realtimeController.stream;

  void emitRealtime(Note note) {
    serverNotes[note.id] = note;
    realtimeController.add(note);
  }
}

class FakeAuthService implements AuthService {
  FakeAuthService({AppUser? initialUser}) : _currentUser = initialUser;

  final StreamController<AppUser?> _controller =
      StreamController<AppUser?>.broadcast();
  AppUser? _currentUser;

  @override
  bool get isConfigured => true;

  @override
  AppUser? get currentUser => _currentUser;

  @override
  Stream<AppUser?> get authStateChanges => _controller.stream;

  void setUser(AppUser? user) {
    _currentUser = user;
    _controller.add(user);
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final user = AppUser(id: 'user-1', email: email, displayName: 'Тест');
    setUser(user);
    return user;
  }

  @override
  Future<AppUser?> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final user = AppUser(
      id: 'user-1',
      email: email,
      displayName: displayName ?? '',
    );
    setUser(user);
    return user;
  }

  @override
  Future<AppUser> updateDisplayName(String displayName) async {
    final updated = (_currentUser ?? const AppUser(id: 'user-1', email: ''))
        .copyWith(displayName: displayName);
    setUser(updated);
    return updated;
  }

  @override
  Future<void> updatePassword(String newPassword) async {}

  @override
  Future<void> signOut() async {
    setUser(null);
  }
}

class FakeConnectivityMonitor implements ConnectivityMonitor {
  FakeConnectivityMonitor({bool initialOnline = true})
      : _online = initialOnline;

  final StreamController<bool> _controller = StreamController<bool>.broadcast();
  bool _online;

  @override
  Future<bool> get isOnline async => _online;

  @override
  Stream<bool> get onStatusChanged => _controller.stream;

  void setOnline(bool online) {
    _online = online;
    _controller.add(online);
  }
}

void main() {
  const testUser = AppUser(
    id: 'user-1',
    email: 'test@example.com',
    displayName: 'Абдуазим',
  );

  group('NotesRepository offline-first sync & accounts', () {
    test('saves offline folders and files locally and pushes when back online',
        () async {
      final local = InMemoryLocalNotesStore();
      final remote = FakeRemoteNotesService();
      final auth = FakeAuthService(initialUser: testUser);
      final connectivity = FakeConnectivityMonitor(initialOnline: false);

      var now = DateTime.utc(2026, 12, 2, 10, 0, 0);
      final repo = NotesRepository(
        localStore: local,
        authService: auth,
        remoteService: remote,
        connectivityMonitor: connectivity,
        clock: () => now,
      );

      await repo.init();

      final folder = await repo.createFolder(name: 'Работа');
      final created = await repo.createNote(
        title: 'Список покупок',
        content: 'Молоко, хлеб',
        folderId: folder.id,
      );
      expect(created.isDirty, isTrue);

      await repo.syncNow();
      expect(repo.currentStatus.state, SyncState.offline);
      expect(repo.currentStatus.pendingCount, 2);
      expect(remote.serverNotes, isEmpty);
      expect(remote.serverFolders, isEmpty);

      // Возвращается интернет — синхронизируются и папка, и файл
      now = now.add(const Duration(minutes: 1));
      connectivity.setOnline(true);
      await repo.syncNow();

      expect(repo.currentStatus.state, SyncState.synced);
      expect(repo.currentStatus.pendingCount, 0);
      expect(remote.serverFolders.containsKey(folder.id), isTrue);
      expect(remote.serverNotes.containsKey(created.id), isTrue);
      expect(remote.serverNotes[created.id]!.folderId, folder.id);

      await repo.dispose();
    });

    test('isolates files and folders between different accounts', () async {
      final local = InMemoryLocalNotesStore();
      final remote = FakeRemoteNotesService();
      final auth = FakeAuthService(initialUser: testUser);
      final connectivity = FakeConnectivityMonitor(initialOnline: true);

      final repo = NotesRepository(
        localStore: local,
        authService: auth,
        remoteService: remote,
        connectivityMonitor: connectivity,
        clock: () => DateTime.utc(2026, 12, 2, 10, 0, 0),
      );
      await repo.init();

      await repo.createFolder(name: 'Личное user-1');
      await repo.createNote(title: 'Секрет user-1');
      expect((await repo.getNotes()).length, 1);
      expect((await repo.getFolders()).length, 1);

      // Переключаемся на другого пользователя
      auth.setUser(const AppUser(id: 'user-2', email: 'other@example.com'));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(await repo.getNotes(), isEmpty);
      expect(await repo.getFolders(), isEmpty);

      await repo.createNote(title: 'Файл user-2');
      expect((await repo.getNotes()).single.title, 'Файл user-2');

      // Возвращаемся в user-1 — его файлы на месте и не смешались с user-2
      auth.setUser(testUser);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final user1Notes = await repo.getNotes();
      expect(user1Notes.length, 1);
      expect(user1Notes.first.title, 'Секрет user-1');

      await repo.dispose();
    });

    test('resolves offline edit conflicts using Last-Write-Wins', () async {
      final local = InMemoryLocalNotesStore();
      final remote = FakeRemoteNotesService();
      final auth = FakeAuthService(initialUser: testUser);
      final connectivity = FakeConnectivityMonitor(initialOnline: true);

      final t1 = DateTime.utc(2026, 12, 2, 10, 0, 0);
      final t2 = DateTime.utc(2026, 12, 2, 10, 5, 0);
      final t3 = DateTime.utc(2026, 12, 2, 10, 10, 0);

      await local.upsertNote(
        Note(
          id: 'note-a',
          userId: testUser.id,
          title: 'Локальная старая',
          content: 'local',
          isPinned: false,
          createdAt: t1,
          updatedAt: t2,
          isDirty: true,
        ),
      );
      remote.serverNotes['note-a'] = Note(
        id: 'note-a',
        userId: testUser.id,
        title: 'Серверная новее',
        content: 'remote wins',
        isPinned: true,
        createdAt: t1,
        updatedAt: t3,
        isDirty: false,
      );

      await local.upsertNote(
        Note(
          id: 'note-b',
          userId: testUser.id,
          title: 'Локальная новее',
          content: 'local wins',
          isPinned: false,
          createdAt: t1,
          updatedAt: t3,
          isDirty: true,
        ),
      );
      remote.serverNotes['note-b'] = Note(
        id: 'note-b',
        userId: testUser.id,
        title: 'Серверная старая',
        content: 'remote old',
        isPinned: false,
        createdAt: t1,
        updatedAt: t2,
        isDirty: false,
      );

      final repo = NotesRepository(
        localStore: local,
        authService: auth,
        remoteService: remote,
        connectivityMonitor: connectivity,
        clock: () => t3,
      );

      await repo.init();
      await repo.syncNow();

      final resolvedA = await local.getNoteById('note-a');
      expect(resolvedA?.title, 'Серверная новее');
      expect(resolvedA?.isPinned, isTrue);

      final resolvedBLocal = await local.getNoteById('note-b');
      expect(resolvedBLocal?.title, 'Локальная новее');
      expect(remote.serverNotes['note-b']?.title, 'Локальная новее');

      await repo.dispose();
    });

    test('propagates soft deletes across devices', () async {
      final local = InMemoryLocalNotesStore();
      final remote = FakeRemoteNotesService();
      final auth = FakeAuthService(initialUser: testUser);
      final connectivity = FakeConnectivityMonitor(initialOnline: true);

      var now = DateTime.utc(2026, 12, 2, 11, 0, 0);
      final repo = NotesRepository(
        localStore: local,
        authService: auth,
        remoteService: remote,
        connectivityMonitor: connectivity,
        clock: () => now,
      );

      await repo.init();
      final note = await repo.createNote(title: 'Временная');
      await repo.syncNow();
      expect(remote.serverNotes[note.id]?.isDeleted, isFalse);

      now = now.add(const Duration(seconds: 30));
      await repo.deleteNote(note);
      await repo.syncNow();

      expect(await repo.getNotes(), isEmpty);
      expect(remote.serverNotes[note.id]?.isDeleted, isTrue);

      await repo.dispose();
    });

    test('applies incoming Supabase Realtime updates immediately', () async {
      final local = InMemoryLocalNotesStore();
      final remote = FakeRemoteNotesService();
      final auth = FakeAuthService(initialUser: testUser);
      final connectivity = FakeConnectivityMonitor(initialOnline: true);

      final t1 = DateTime.utc(2026, 12, 2, 12, 0, 0);
      final repo = NotesRepository(
        localStore: local,
        authService: auth,
        remoteService: remote,
        connectivityMonitor: connectivity,
        clock: () => t1,
      );

      await repo.init();

      remote.emitRealtime(
        Note(
          id: 'from-android',
          userId: testUser.id,
          title: 'Заметка с телефона',
          content: 'Прилетела в реальном времени',
          isPinned: false,
          createdAt: t1,
          updatedAt: t1,
        ),
      );

      await Future<void>.delayed(const Duration(milliseconds: 20));
      final notes = await repo.getNotes();
      expect(notes.length, 1);
      expect(notes.first.title, 'Заметка с телефона');

      await repo.dispose();
    });
  });
}
