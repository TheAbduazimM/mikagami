import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/notes_repository.dart';
import '../../../../data/services/auth_service.dart';
import '../../../../data/services/image_storage_service.dart';
import '../../../../domain/models/note.dart';
import '../../../../domain/models/note_folder.dart';
import '../../../../domain/models/sync_status.dart';

enum FolderFilterType { all, unfiled, folder }

class FolderSelection {
  const FolderSelection.all()
      : type = FolderFilterType.all,
        folderId = null;

  const FolderSelection.unfiled()
      : type = FolderFilterType.unfiled,
        folderId = null;

  const FolderSelection.folder(String id)
      : type = FolderFilterType.folder,
        folderId = id;

  final FolderFilterType type;
  final String? folderId;

  @override
  bool operator ==(Object other) {
    return other is FolderSelection &&
        other.type == type &&
        other.folderId == folderId;
  }

  @override
  int get hashCode => Object.hash(type, folderId);
}

class NotesViewModel extends ChangeNotifier {
  NotesViewModel({required this._repository});

  final NotesRepository _repository;

  StreamSubscription<void>? _notesSub;
  StreamSubscription<SyncStatus>? _syncSub;
  StreamSubscription<AppUser?>? _authSub;
  Timer? _autosaveTimer;
  bool _disposed = false;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  List<Note> _allNotes = const [];
  List<Note> _notes = const [];
  List<Note> get notes => List.unmodifiable(_notes);
  int get totalNotesCount => _allNotes.length;
  int get unfiledNotesCount =>
      _allNotes.where((n) => n.folderId == null).length;

  List<NoteFolder> _folders = const [];
  List<NoteFolder> get folders => List.unmodifiable(_folders);

  FolderSelection _folderSelection = const FolderSelection.all();
  FolderSelection get folderSelection => _folderSelection;

  int noteCountForFolder(String folderId) =>
      _allNotes.where((n) => n.folderId == folderId).length;

  NoteFolder? findFolderById(String? folderId) {
    if (folderId == null) return null;
    for (final folder in _folders) {
      if (folder.id == folderId) return folder;
    }
    return null;
  }

  String get activeFolderTitle {
    return switch (_folderSelection.type) {
      FolderFilterType.all => 'Все файлы',
      FolderFilterType.unfiled => 'Без папки',
      FolderFilterType.folder =>
        findFolderById(_folderSelection.folderId)?.name ?? 'Все файлы',
    };
  }

  List<Note> get pinnedNotes => _notes.where((n) => n.isPinned).toList();
  List<Note> get otherNotes => _notes.where((n) => !n.isPinned).toList();

  String? _selectedNoteId;
  String? get selectedNoteId => _selectedNoteId;

  Note? get selectedNote {
    final id = _selectedNoteId;
    if (id == null) return null;
    for (final note in _notes) {
      if (note.id == id) return note;
    }
    return null;
  }

  String _searchQuery = '';
  String get searchQuery => _searchQuery;

  SyncStatus _syncStatus = SyncStatus.initial;
  SyncStatus get syncStatus => _syncStatus;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  bool _hasUnsavedDraft = false;
  bool get hasUnsavedDraft => _hasUnsavedDraft;

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  AuthService get authService => _repository.authService;
  ImageStorageService get imageStorage => _repository.imageStorage;
  AppUser? get currentUser => _repository.authService.currentUser;
  bool get isCloudConfigured => _repository.authService.isConfigured;

  Future<void> init() async {
    _isLoading = true;
    _safeNotify();

    await _repository.init();
    if (_disposed) return;
    _syncStatus = _repository.currentStatus;

    _notesSub = _repository.onNotesChanged.listen((_) {
      unawaited(reloadNotes());
    });

    _syncSub = _repository.onSyncStatusChanged.listen((status) {
      _syncStatus = status;
      _safeNotify();
    });

    _authSub = _repository.authService.authStateChanges.listen((_) {
      _folderSelection = const FolderSelection.all();
      _selectedNoteId = null;
      unawaited(reloadNotes());
    });

    await reloadNotes();
    _isLoading = false;
    _safeNotify();
  }

  Future<void> reloadNotes() async {
    if (_disposed) return;
    _folders = await _repository.getFolders();
    if (_disposed) return;

    if (_folderSelection.type == FolderFilterType.folder &&
        findFolderById(_folderSelection.folderId) == null) {
      _folderSelection = const FolderSelection.all();
    }

    _allNotes = await _repository.getNotes();
    if (_disposed) return;

    _notes = await _repository.getNotes(
      query: _searchQuery,
      folderId: _folderSelection.type == FolderFilterType.folder
          ? _folderSelection.folderId
          : null,
      onlyUnfiled: _folderSelection.type == FolderFilterType.unfiled,
    );
    if (_disposed) return;

    if (_selectedNoteId != null &&
        !_notes.any((note) => note.id == _selectedNoteId)) {
      _selectedNoteId = _notes.isNotEmpty ? _notes.first.id : null;
    }

    _safeNotify();
  }

  Future<void> selectFolder(FolderSelection selection) async {
    if (_folderSelection == selection) return;
    _folderSelection = selection;
    _selectedNoteId = null;
    await reloadNotes();
  }

  Future<NoteFolder> createFolder({
    required String name,
    String colorHex = '#4F46E5',
  }) async {
    final folder = await _repository.createFolder(
      name: name,
      colorHex: colorHex,
    );
    _folderSelection = FolderSelection.folder(folder.id);
    await reloadNotes();
    return folder;
  }

  Future<void> updateFolder(
    NoteFolder folder, {
    String? name,
    String? colorHex,
  }) async {
    await _repository.updateFolder(folder, name: name, colorHex: colorHex);
    await reloadNotes();
  }

  Future<void> deleteFolder(NoteFolder folder) async {
    if (_folderSelection.folderId == folder.id) {
      _folderSelection = const FolderSelection.all();
    }
    await _repository.deleteFolder(folder);
    await reloadNotes();
  }

  Future<void> setSearchQuery(String query) async {
    if (_searchQuery == query) return;
    _searchQuery = query;
    await reloadNotes();
  }

  void selectNote(String? noteId) {
    if (_selectedNoteId == noteId) return;
    _selectedNoteId = noteId;
    _hasUnsavedDraft = false;
    _safeNotify();
  }

  /// Создаёт новый файл-заметку (автоматически попадает в текущую открытую папку).
  Future<Note> createNote({String title = '', String content = ''}) async {
    if (_searchQuery.isNotEmpty) {
      _searchQuery = '';
    }
    final activeFolderId = _folderSelection.type == FolderFilterType.folder
        ? _folderSelection.folderId
        : null;
    final created = await _repository.createNote(
      title: title,
      content: content,
      folderId: activeFolderId,
    );
    _selectedNoteId = created.id;
    await reloadNotes();
    return created;
  }

  Future<Note> duplicateNote(Note source) async {
    final copy = await _repository.duplicateNote(source);
    _selectedNoteId = copy.id;
    await reloadNotes();
    return copy;
  }

  Future<void> moveNoteToFolder(Note note, String? folderId) async {
    await _repository.moveNoteToFolder(note, folderId);
    await reloadNotes();
  }

  /// Планирует автосохранение заметки (debounce 400 мс) при вводе текста.
  void scheduleSave({
    required Note note,
    required String title,
    required String content,
  }) {
    if (note.title == title && note.content == content) return;

    _hasUnsavedDraft = true;
    _safeNotify();

    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(
        saveImmediately(note: note, title: title, content: content),
      );
    });
  }

  Future<Note> saveImmediately({
    required Note note,
    required String title,
    required String content,
  }) async {
    _autosaveTimer?.cancel();
    _hasUnsavedDraft = false;

    if (note.title == title && note.content == content) {
      _safeNotify();
      return note;
    }

    final saved = await _repository.saveNote(
      note.copyWith(title: title, content: content),
    );
    return saved;
  }

  Future<void> togglePin(Note note) async {
    await _repository.togglePin(note);
  }

  Future<Note> deleteNote(Note note) async {
    _autosaveTimer?.cancel();
    _hasUnsavedDraft = false;
    if (_selectedNoteId == note.id) {
      _selectedNoteId = null;
    }
    return _repository.deleteNote(note);
  }

  Future<void> restoreNote(Note note) async {
    final restored = await _repository.restoreNote(note);
    _selectedNoteId = restored.id;
    await reloadNotes();
  }

  Future<void> syncNow() async {
    await _repository.syncNow();
  }

  Future<void> updateDisplayName(String displayName) async {
    await _repository.authService.updateDisplayName(displayName);
    _safeNotify();
  }

  Future<void> updatePassword(String newPassword) async {
    await _repository.authService.updatePassword(newPassword);
  }

  void toggleThemeMode() {
    _themeMode = switch (_themeMode) {
      ThemeMode.system => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.light,
      ThemeMode.light => ThemeMode.system,
    };
    _safeNotify();
  }

  @override
  void dispose() {
    _disposed = true;
    _autosaveTimer?.cancel();
    unawaited(_notesSub?.cancel());
    unawaited(_syncSub?.cancel());
    unawaited(_authSub?.cancel());
    super.dispose();
  }
}
