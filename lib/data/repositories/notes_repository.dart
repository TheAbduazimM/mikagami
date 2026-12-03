import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/note.dart';
import '../../domain/models/note_folder.dart';
import '../../domain/models/sync_status.dart';
import '../services/auth_service.dart';
import '../services/image_storage_service.dart';
import '../services/local_notes_store.dart';
import '../services/remote_notes_service.dart';

/// Провайдер состояния сети (вынесен для удобного тестирования).
abstract class ConnectivityMonitor {
  Future<bool> get isOnline;
  Stream<bool> get onStatusChanged;
}

class DeviceConnectivityMonitor implements ConnectivityMonitor {
  DeviceConnectivityMonitor({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((result) => result != ConnectivityResult.none);
  }

  @override
  Future<bool> get isOnline async {
    final results = await _connectivity.checkConnectivity();
    return _hasConnection(results);
  }

  @override
  Stream<bool> get onStatusChanged =>
      _connectivity.onConnectivityChanged.map(_hasConnection).distinct();
}

/// Единый источник правды (Offline-First Repository):
/// - Хранит папки и файлы-заметки в локальной SQLite с изоляцией по аккаунту (`userId`).
/// - Синхронизирует папки и файлы двусторонне с Supabase (сначала папки, затем заметки).
/// - Разрешает конфликты по Last-Write-Wins (по UTC-метке `updatedAt`).
/// - Слушает Supabase Realtime для мгновенного обновления на Windows и Android.
class NotesRepository {
  NotesRepository({
    required this._localStore,
    required this._authService,
    this._remoteService,
    ImageStorageService? imageStorage,
    ConnectivityMonitor? connectivityMonitor,
    Uuid? uuid,
    DateTime Function()? clock,
  })  : _imageStorage = imageStorage ?? ImageStorageService(),
        _connectivityMonitor = connectivityMonitor ?? DeviceConnectivityMonitor(),
        _uuid = uuid ?? const Uuid(),
        _clock = clock ?? (() => DateTime.now().toUtc());

  final LocalNotesStore _localStore;
  final AuthService _authService;
  final RemoteNotesService? _remoteService;
  final ImageStorageService _imageStorage;
  final ConnectivityMonitor _connectivityMonitor;
  final Uuid _uuid;
  final DateTime Function() _clock;

  final StreamController<void> _notesChangedController =
      StreamController<void>.broadcast();
  final StreamController<SyncStatus> _syncStatusController =
      StreamController<SyncStatus>.broadcast();

  StreamSubscription<bool>? _connectivitySub;
  StreamSubscription<AppUser?>? _authSub;
  StreamSubscription<Note>? _noteRealtimeSub;
  StreamSubscription<NoteFolder>? _folderRealtimeSub;
  Timer? _debouncedSyncTimer;

  Completer<void>? _activeSyncCompleter;
  bool _pendingSyncRequested = false;

  SyncStatus _currentStatus = SyncStatus.initial;
  SyncStatus get currentStatus => _currentStatus;

  Stream<void> get onNotesChanged => _notesChangedController.stream;
  Stream<SyncStatus> get onSyncStatusChanged => _syncStatusController.stream;

  AuthService get authService => _authService;
  ImageStorageService get imageStorage => _imageStorage;

  String? get _activeUserId => _authService.currentUser?.id;

  bool get canSync =>
      _remoteService != null &&
      _authService.isConfigured &&
      _authService.currentUser != null;

  Future<void> init() async {
    await _localStore.init();
    await _refreshStatusWithoutSync();

    _connectivitySub = _connectivityMonitor.onStatusChanged.listen((online) {
      if (online && canSync) {
        unawaited(syncNow());
      } else if (!online && canSync) {
        unawaited(_refreshStatusWithoutSync(forceOffline: true));
      }
    });

    _authSub = _authService.authStateChanges.listen((user) {
      _restartRealtimeSubscriptions(user);
      if (user != null) {
        unawaited(_adoptLocalItemsAndSync(user.id));
      } else {
        _emitStatus(const SyncStatus(state: SyncState.localOnly));
        _notifyNotesChanged();
      }
    });

    final currentUser = _authService.currentUser;
    if (currentUser != null) {
      _restartRealtimeSubscriptions(currentUser);
      unawaited(syncNow());
    }
  }

  // -------------------- Папки --------------------

  Future<List<NoteFolder>> getFolders() {
    return _localStore.getActiveFolders(userId: _activeUserId);
  }

  Future<NoteFolder> createFolder({
    required String name,
    String colorHex = '#4F46E5',
  }) async {
    final now = _clock();
    final folder = NoteFolder(
      id: _uuid.v4(),
      userId: _activeUserId,
      name: name.trim().isEmpty ? 'Новая папка' : name.trim(),
      colorHex: colorHex,
      createdAt: now,
      updatedAt: now,
      isDirty: true,
    );
    await _localStore.upsertFolder(folder);
    _notifyNotesChanged();
    _scheduleSync();
    return folder;
  }

  Future<NoteFolder> updateFolder(
    NoteFolder folder, {
    String? name,
    String? colorHex,
  }) async {
    final updated = folder.copyWith(
      userId: folder.userId ?? _activeUserId,
      name: name != null && name.trim().isNotEmpty ? name.trim() : folder.name,
      colorHex: colorHex ?? folder.colorHex,
      updatedAt: _clock(),
      isDirty: true,
    );
    await _localStore.upsertFolder(updated);
    _notifyNotesChanged();
    _scheduleSync();
    return updated;
  }

  /// Удаляет папку (мягкое удаление) и переносит все её файлы в «Без папки».
  Future<void> deleteFolder(NoteFolder folder) async {
    final now = _clock();
    await _localStore.clearFolderFromNotes(folder.id, updatedAt: now);
    final deleted = folder.copyWith(
      userId: folder.userId ?? _activeUserId,
      deletedAt: now,
      updatedAt: now,
      isDirty: true,
    );
    await _localStore.upsertFolder(deleted);
    _notifyNotesChanged();
    _scheduleSync();
  }

  // -------------------- Файлы / Заметки --------------------

  Future<List<Note>> getNotes({
    String? query,
    String? folderId,
    bool onlyUnfiled = false,
  }) {
    return _localStore.getActiveNotes(
      userId: _activeUserId,
      query: query,
      folderId: folderId,
      onlyUnfiled: onlyUnfiled,
    );
  }

  Future<Note?> getNoteById(String id) {
    return _localStore.getNoteById(id);
  }

  Future<Note> createNote({
    String title = '',
    String content = '',
    String? folderId,
  }) async {
    final now = _clock();
    final note = Note(
      id: _uuid.v4(),
      userId: _activeUserId,
      folderId: folderId,
      title: title,
      content: content,
      isPinned: false,
      createdAt: now,
      updatedAt: now,
      isDirty: true,
    );

    await _localStore.upsertNote(note);
    _notifyNotesChanged();
    _scheduleSync();
    return note;
  }

  Future<Note> duplicateNote(Note source) async {
    final copyTitle = source.title.trim().isEmpty
        ? '${source.displayTitle} (копия)'
        : '${source.title.trim()} (копия)';
    return createNote(
      title: copyTitle,
      content: source.content,
      folderId: source.folderId,
    );
  }

  Future<Note> moveNoteToFolder(Note note, String? folderId) async {
    final moved = folderId == null
        ? note.copyWith(clearFolderId: true)
        : note.copyWith(folderId: folderId);
    return saveNote(moved);
  }

  Future<Note> saveNote(Note note) async {
    final updated = note.copyWith(
      userId: note.userId ?? _activeUserId,
      updatedAt: _clock(),
      isDirty: true,
    );
    await _localStore.upsertNote(updated);
    _notifyNotesChanged();
    _scheduleSync();
    return updated;
  }

  Future<Note> togglePin(Note note) async {
    return saveNote(note.copyWith(isPinned: !note.isPinned));
  }

  /// Мягкое удаление файла (синхронизируется на все устройства).
  Future<Note> deleteNote(Note note) async {
    final now = _clock();
    final deleted = note.copyWith(
      userId: note.userId ?? _activeUserId,
      deletedAt: now,
      updatedAt: now,
      isPinned: false,
      isDirty: true,
    );
    await _localStore.upsertNote(deleted);
    _notifyNotesChanged();
    _scheduleSync();
    return deleted;
  }

  /// Восстановление только что удалённого файла.
  Future<Note> restoreNote(Note note) async {
    final restored = note.copyWith(
      clearDeletedAt: true,
      updatedAt: _clock(),
      isDirty: true,
    );
    await _localStore.upsertNote(restored);
    _notifyNotesChanged();
    _scheduleSync();
    return restored;
  }

  // -------------------- Синхронизация --------------------

  Future<int> _countDirtyForActiveUser() async {
    final userId = _activeUserId;
    final dirtyNotes = await _localStore.getDirtyNotes(userId: userId);
    final dirtyFolders = await _localStore.getDirtyFolders(userId: userId);
    return dirtyNotes.length + dirtyFolders.length;
  }

  /// Принудительная двусторонняя синхронизация папок и заметок с облаком.
  Future<void> syncNow() async {
    final remote = _remoteService;
    final user = _authService.currentUser;

    if (remote == null || user == null) {
      final pending = await _countDirtyForActiveUser();
      _emitStatus(
        SyncStatus(
          state: SyncState.localOnly,
          pendingCount: pending,
        ),
      );
      return;
    }

    if (_activeSyncCompleter != null) {
      _pendingSyncRequested = true;
      await _activeSyncCompleter!.future;
      return;
    }

    final completer = Completer<void>();
    _activeSyncCompleter = completer;

    try {
      do {
        _pendingSyncRequested = false;
        await _runSingleSyncPass(remote, user);
      } while (_pendingSyncRequested);
    } finally {
      _activeSyncCompleter = null;
      if (!completer.isCompleted) {
        completer.complete();
      }
    }
  }

  Future<void> _runSingleSyncPass(
    RemoteNotesService remote,
    AppUser user,
  ) async {
    final online = await _connectivityMonitor.isOnline;
    if (!online) {
      final pending = await _countDirtyForActiveUser();
      _emitStatus(
        _currentStatus.copyWith(
          state: SyncState.offline,
          pendingCount: pending,
          clearError: true,
        ),
      );
      return;
    }

    final pendingBefore = await _countDirtyForActiveUser();
    _emitStatus(
      _currentStatus.copyWith(
        state: SyncState.syncing,
        pendingCount: pendingBefore,
        clearError: true,
      ),
    );

    try {
      final lastSyncedAt = await _localStore.getLastSyncedAt(user.id);

      // 1. Синхронизация папок (сначала pull + LWW, затем push — до заметок из-за FK folder_id)
      final remoteFolders = await remote.fetchFolders(
        user.id,
        since: lastSyncedAt,
      );
      final foldersToSaveLocally = <NoteFolder>[];
      for (final remoteFolder in remoteFolders) {
        final localFolder = await _localStore.getFolderById(remoteFolder.id);
        final shouldTakeRemote = localFolder == null ||
            (!localFolder.isDirty &&
                !remoteFolder.updatedAt.isBefore(localFolder.updatedAt)) ||
            remoteFolder.updatedAt.isAfter(localFolder.updatedAt);
        if (shouldTakeRemote) {
          foldersToSaveLocally.add(remoteFolder.copyWith(isDirty: false));
        }
      }
      if (foldersToSaveLocally.isNotEmpty) {
        await _localStore.upsertFolders(foldersToSaveLocally);
      }

      final dirtyFolders = await _localStore.getDirtyFolders(userId: user.id);
      if (dirtyFolders.isNotEmpty) {
        final normalizedFolders = dirtyFolders
            .map((f) => f.copyWith(userId: user.id))
            .toList();
        await remote.upsertFolders(user.id, normalizedFolders);

        final cleanFolders = <NoteFolder>[];
        for (final pushed in normalizedFolders) {
          final latestLocal = await _localStore.getFolderById(pushed.id);
          if (latestLocal != null &&
              latestLocal.updatedAt == pushed.updatedAt) {
            cleanFolders.add(pushed.copyWith(isDirty: false));
          }
        }
        if (cleanFolders.isNotEmpty) {
          await _localStore.upsertFolders(cleanFolders);
        }
      }

      // 2. Синхронизация файлов-заметок (pull + LWW, затем push)
      final remoteNotes = await remote.fetchNotes(
        user.id,
        since: lastSyncedAt,
      );

      final notesToSaveLocally = <Note>[];
      for (final remoteNote in remoteNotes) {
        final localNote = await _localStore.getNoteById(remoteNote.id);
        final shouldTakeRemote = localNote == null ||
            (!localNote.isDirty &&
                !remoteNote.updatedAt.isBefore(localNote.updatedAt)) ||
            remoteNote.updatedAt.isAfter(localNote.updatedAt);
        if (shouldTakeRemote) {
          notesToSaveLocally.add(remoteNote.copyWith(isDirty: false));
        }
      }

      if (notesToSaveLocally.isNotEmpty) {
        await _localStore.upsertNotes(notesToSaveLocally);
      }

      final dirtyNotes = await _localStore.getDirtyNotes(userId: user.id);
      if (dirtyNotes.isNotEmpty) {
        final normalizedNotes = dirtyNotes
            .map((note) => note.copyWith(userId: user.id))
            .toList();

        for (final note in normalizedNotes) {
          await _imageStorage.syncNoteImages(note.content, userId: user.id);
        }

        await remote.upsertNotes(user.id, normalizedNotes);

        final cleanNotes = <Note>[];
        for (final pushed in normalizedNotes) {
          final latestLocal = await _localStore.getNoteById(pushed.id);
          if (latestLocal != null &&
              latestLocal.updatedAt == pushed.updatedAt) {
            cleanNotes.add(pushed.copyWith(isDirty: false));
          }
        }
        if (cleanNotes.isNotEmpty) {
          await _localStore.upsertNotes(cleanNotes);
        }
      }

      final syncedAt = _clock();
      await _localStore.setLastSyncedAt(user.id, syncedAt);

      final remainingPending = await _countDirtyForActiveUser();
      _emitStatus(
        SyncStatus(
          state: SyncState.synced,
          pendingCount: remainingPending,
          lastSyncedAt: syncedAt,
        ),
      );
      _notifyNotesChanged();
    } catch (error) {
      final onlineNow = await _connectivityMonitor.isOnline;
      final remainingPending = await _countDirtyForActiveUser();
      _emitStatus(
        _currentStatus.copyWith(
          state: onlineNow ? SyncState.error : SyncState.offline,
          pendingCount: remainingPending,
          errorMessage: onlineNow ? error.toString() : null,
          clearError: !onlineNow,
        ),
      );
    }
  }

  /// При входе в аккаунт переносит локальные гостевые папки и файлы в аккаунт и синхронизирует.
  Future<void> _adoptLocalItemsAndSync(String userId) async {
    final unownedFolders = await _localStore.getUnownedActiveFolders();
    if (unownedFolders.isNotEmpty) {
      await _localStore.upsertFolders(
        unownedFolders
            .map((f) => f.copyWith(userId: userId, isDirty: true))
            .toList(),
      );
    }

    final unownedNotes = await _localStore.getUnownedActiveNotes();
    if (unownedNotes.isNotEmpty) {
      await _localStore.upsertNotes(
        unownedNotes
            .map((n) => n.copyWith(userId: userId, isDirty: true))
            .toList(),
      );
    }

    _notifyNotesChanged();
    await syncNow();
  }

  void _restartRealtimeSubscriptions(AppUser? user) {
    unawaited(_noteRealtimeSub?.cancel());
    unawaited(_folderRealtimeSub?.cancel());
    _noteRealtimeSub = null;
    _folderRealtimeSub = null;

    final remote = _remoteService;
    if (remote == null || user == null) return;

    _folderRealtimeSub = remote.watchFolderChanges(user.id).listen((folder) {
      unawaited(_applyRealtimeFolder(folder));
    });

    _noteRealtimeSub = remote.watchRemoteChanges(user.id).listen((note) {
      unawaited(_applyRealtimeNote(note));
    });
  }

  Future<void> _applyRealtimeFolder(NoteFolder remoteFolder) async {
    final localFolder = await _localStore.getFolderById(remoteFolder.id);
    final shouldApply = localFolder == null ||
        (!localFolder.isDirty &&
            !remoteFolder.updatedAt.isBefore(localFolder.updatedAt)) ||
        remoteFolder.updatedAt.isAfter(localFolder.updatedAt);

    if (shouldApply) {
      await _localStore.upsertFolder(remoteFolder.copyWith(isDirty: false));
      _notifyNotesChanged();
    }
  }

  Future<void> _applyRealtimeNote(Note remoteNote) async {
    final localNote = await _localStore.getNoteById(remoteNote.id);
    final shouldApply = localNote == null ||
        (!localNote.isDirty &&
            !remoteNote.updatedAt.isBefore(localNote.updatedAt)) ||
        remoteNote.updatedAt.isAfter(localNote.updatedAt);

    if (shouldApply) {
      await _localStore.upsertNote(remoteNote.copyWith(isDirty: false));
      _notifyNotesChanged();
    }
  }

  void _scheduleSync() {
    if (!canSync) {
      unawaited(_refreshStatusWithoutSync());
      return;
    }
    _debouncedSyncTimer?.cancel();
    _debouncedSyncTimer = Timer(const Duration(milliseconds: 900), () {
      unawaited(syncNow());
    });
  }

  Future<void> _refreshStatusWithoutSync({bool forceOffline = false}) async {
    final pending = await _countDirtyForActiveUser();
    if (!canSync) {
      _emitStatus(
        SyncStatus(
          state: SyncState.localOnly,
          pendingCount: pending,
        ),
      );
      return;
    }

    final online = forceOffline ? false : await _connectivityMonitor.isOnline;
    if (!online) {
      _emitStatus(
        _currentStatus.copyWith(
          state: SyncState.offline,
          pendingCount: pending,
          clearError: true,
        ),
      );
    } else {
      _emitStatus(
        _currentStatus.copyWith(
          pendingCount: pending,
        ),
      );
    }
  }

  void _notifyNotesChanged() {
    if (!_notesChangedController.isClosed) {
      _notesChangedController.add(null);
    }
  }

  void _emitStatus(SyncStatus status) {
    _currentStatus = status;
    if (!_syncStatusController.isClosed) {
      _syncStatusController.add(status);
    }
  }

  Future<void> dispose() async {
    _debouncedSyncTimer?.cancel();
    await _connectivitySub?.cancel();
    await _authSub?.cancel();
    await _noteRealtimeSub?.cancel();
    await _folderRealtimeSub?.cancel();
    await _notesChangedController.close();
    await _syncStatusController.close();
    await _localStore.close();
  }
}
