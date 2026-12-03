import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/update_service.dart';
import '../../../../data/services/window_fullscreen_service.dart';
import '../../../../domain/models/note.dart';
import '../../../../domain/models/note_folder.dart';
import '../../../../domain/models/sync_status.dart';
import '../../../core/update_dialog.dart';
import '../view_models/notes_view_model.dart';
import 'folders_sidebar.dart';
import 'note_editor_pane.dart';
import 'notes_list_pane.dart';
import 'sync_settings_sheet.dart';

const double _wideLayoutBreakpoint = 720.0;
const double _threePaneBreakpoint = 980.0;

class _CreateNoteIntent extends Intent {
  const _CreateNoteIntent();
}

class _SyncNowIntent extends Intent {
  const _SyncNowIntent();
}

class _ToggleFullscreenEditorIntent extends Intent {
  const _ToggleFullscreenEditorIntent();
}

class _ExitFullscreenEditorIntent extends Intent {
  const _ExitFullscreenEditorIntent();
}

class _FocusSearchIntent extends Intent {
  const _FocusSearchIntent();
}

class NotesHomeScreen extends StatefulWidget {
  const NotesHomeScreen({
    super.key,
    required this.viewModel,
    required this.onOpenAuthScreen,
    this.enableAutoUpdateCheck = true,
  });

  final NotesViewModel viewModel;
  final VoidCallback onOpenAuthScreen;
  final bool enableAutoUpdateCheck;

  @override
  State<NotesHomeScreen> createState() => _NotesHomeScreenState();
}

class _NotesHomeScreenState extends State<NotesHomeScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final FocusNode _searchFocusNode = FocusNode();
  final UpdateService _updateService = UpdateService();
  bool _mobileShowingEditor = false;
  bool _isEditorFullscreen = false;
  bool _updateChecked = false;

  @override
  void initState() {
    super.initState();
    if (widget.enableAutoUpdateCheck) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_checkForUpdatesSilently());
      });
    }
  }

  Future<void> _checkForUpdatesSilently() async {
    if (_updateChecked) return;
    _updateChecked = true;
    final update = await _updateService.checkForUpdate();
    if (update != null && mounted) {
      await showAppUpdateDialog(
        context,
        info: update,
        updateService: _updateService,
      );
    }
  }

  Future<void> _setEditorFullscreen(bool enabled) async {
    if (enabled && widget.viewModel.selectedNote == null) {
      if (widget.viewModel.notes.isNotEmpty) {
        widget.viewModel.selectNote(widget.viewModel.notes.first.id);
      } else {
        await widget.viewModel.createNote();
      }
    }

    if (!mounted) return;
    setState(() {
      _isEditorFullscreen = enabled;
      if (enabled) {
        _mobileShowingEditor = true;
      }
    });

    await WindowFullscreenService.setFullScreen(enabled);
  }

  Future<void> _toggleEditorFullscreen() async {
    await _setEditorFullscreen(!_isEditorFullscreen);
  }

  @override
  void dispose() {
    if (_isEditorFullscreen) {
      unawaited(WindowFullscreenService.setFullScreen(false));
    }
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _handleCreateNote({required bool isWide}) async {
    await widget.viewModel.createNote();
    if (!isWide && mounted) {
      setState(() => _mobileShowingEditor = true);
    }
  }

  Future<void> _handleDuplicateNote(Note note, {required bool isWide}) async {
    await widget.viewModel.duplicateNote(note);
    if (!isWide && mounted) {
      setState(() => _mobileShowingEditor = true);
    }
  }

  Future<void> _handleDeleteNote(Note note, {required bool isWide}) async {
    final deleted = await widget.viewModel.deleteNote(note);
    if (!isWide && mounted) {
      setState(() => _mobileShowingEditor = false);
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 5),
          persist: false,
          content: Text('Файл «${note.displayTitle}» удалён'),
          action: SnackBarAction(
            label: 'Отменить',
            onPressed: () {
              unawaited(widget.viewModel.restoreNote(deleted));
            },
          ),
        ),
      );
  }

  Future<void> _showFolderDialog({NoteFolder? existing}) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    var selectedColor = existing?.colorHex ?? folderPaletteHex.first;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                existing == null ? 'Новая папка' : 'Редактировать папку',
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Название папки',
                      hintText: 'Например: Работа, Идеи, Личное',
                    ),
                    onSubmitted: (_) => Navigator.of(context).pop(true),
                  ),
                  const SizedBox(height: 16),
                  const Text('Цвет папки'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      for (final hex in folderPaletteHex)
                        GestureDetector(
                          onTap: () =>
                              setDialogState(() => selectedColor = hex),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: parseFolderColor(hex),
                              shape: BoxShape.circle,
                              border: selectedColor == hex
                                  ? Border.all(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      width: 2.5,
                                    )
                                  : null,
                            ),
                            child: selectedColor == hex
                                ? const Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(existing == null ? 'Создать' : 'Сохранить'),
                ),
              ],
            );
          },
        );
      },
    );

    final folderName = nameController.text.trim();
    nameController.dispose();

    if (confirmed != true || folderName.isEmpty) return;

    if (existing == null) {
      await widget.viewModel.createFolder(
        name: folderName,
        colorHex: selectedColor,
      );
    } else {
      await widget.viewModel.updateFolder(
        existing,
        name: folderName,
        colorHex: selectedColor,
      );
    }
  }

  Future<void> _confirmDeleteFolder(NoteFolder folder) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Удалить папку «${folder.name}»?'),
        content: const Text(
          'Файлы внутри этой папки не удалятся — они переместятся в раздел «Без папки».',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.viewModel.deleteFolder(folder);
    }
  }

  Future<void> _showMoveToFolderDialog(Note note) async {
    final folders = widget.viewModel.folders;
    final selected = await showDialog<String?>(
      context: context,
      builder: (context) {
        return SimpleDialog(
          title: const Text('Переместить файл в папку'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop('__unfiled__'),
              child: Row(
                children: [
                  const Icon(Icons.description_outlined, size: 20),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Без папки')),
                  if (note.folderId == null)
                    const Icon(Icons.check_rounded, size: 18),
                ],
              ),
            ),
            for (final folder in folders)
              SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(folder.id),
                child: Row(
                  children: [
                    Icon(
                      Icons.folder_rounded,
                      size: 20,
                      color: parseFolderColor(folder.colorHex),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(folder.name)),
                    if (note.folderId == folder.id)
                      const Icon(Icons.check_rounded, size: 18),
                  ],
                ),
              ),
          ],
        );
      },
    );

    if (selected == null) return;
    await widget.viewModel.moveNoteToFolder(
      note,
      selected == '__unfiled__' ? null : selected,
    );
  }

  Future<void> _openSyncSettings({required bool isWide}) async {
    if (isWide) {
      await showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SyncSettingsSheet(
              viewModel: widget.viewModel,
              onOpenAuthScreen: widget.onOpenAuthScreen,
            ),
          ),
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SyncSettingsSheet(
            viewModel: widget.viewModel,
            onOpenAuthScreen: widget.onOpenAuthScreen,
          ),
        ),
      );
    }
  }

  Widget _buildFloatingButtons({required bool isWide}) {
    final isSyncing = widget.viewModel.syncStatus.state == SyncState.syncing;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FloatingActionButton(
          heroTag: isWide ? 'desktop_new_file_fab' : 'mobile_new_file_fab',
          tooltip: 'Новый файл',
          onPressed: () => unawaited(_handleCreateNote(isWide: isWide)),
          child: const Icon(Icons.note_add_outlined),
        ),
        const SizedBox(height: 12),
        FloatingActionButton.small(
          heroTag: isWide ? 'desktop_sync_fab' : 'mobile_sync_fab',
          tooltip: 'Синхронизировать',
          onPressed: () {
            if (widget.viewModel.currentUser == null) {
              unawaited(_openSyncSettings(isWide: isWide));
            } else {
              unawaited(widget.viewModel.syncNow());
            }
          },
          child: isSyncing
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.sync_rounded),
        ),
      ],
    );
  }

  Widget _buildFoldersSidebar({
    required bool closeDrawerOnSelect,
    required bool isWide,
  }) {
    final vm = widget.viewModel;
    return FoldersSidebar(
      folders: vm.folders,
      selection: vm.folderSelection,
      totalNotesCount: vm.totalNotesCount,
      unfiledNotesCount: vm.unfiledNotesCount,
      noteCountForFolder: vm.noteCountForFolder,
      currentUser: vm.currentUser,
      onSelect: (selection) {
        unawaited(vm.selectFolder(selection));
        if (closeDrawerOnSelect && mounted) {
          Navigator.of(context).pop();
        }
      },
      onCreateFolder: () => unawaited(_showFolderDialog()),
      onEditFolder: (folder) => unawaited(_showFolderDialog(existing: folder)),
      onDeleteFolder: (folder) => unawaited(_confirmDeleteFolder(folder)),
      onOpenAccount: () {
        if (closeDrawerOnSelect && mounted) {
          Navigator.of(context).pop();
        }
        unawaited(_openSyncSettings(isWide: isWide));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= _wideLayoutBreakpoint;
        final isThreePane = constraints.maxWidth >= _threePaneBreakpoint;

        return Shortcuts(
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.keyN, control: true):
                _CreateNoteIntent(),
            SingleActivator(LogicalKeyboardKey.keyS, control: true):
                _SyncNowIntent(),
            SingleActivator(LogicalKeyboardKey.keyF, control: true):
                _ToggleFullscreenEditorIntent(),
            SingleActivator(LogicalKeyboardKey.f11):
                _ToggleFullscreenEditorIntent(),
            SingleActivator(LogicalKeyboardKey.escape):
                _ExitFullscreenEditorIntent(),
            SingleActivator(
              LogicalKeyboardKey.keyF,
              control: true,
              shift: true,
            ): _FocusSearchIntent(),
          },
          child: Actions(
            actions: <Type, Action<Intent>>{
              _CreateNoteIntent: CallbackAction<_CreateNoteIntent>(
                onInvoke: (_) {
                  unawaited(_handleCreateNote(isWide: isWide));
                  return null;
                },
              ),
              _SyncNowIntent: CallbackAction<_SyncNowIntent>(
                onInvoke: (_) {
                  unawaited(widget.viewModel.syncNow());
                  return null;
                },
              ),
              _ToggleFullscreenEditorIntent:
                  CallbackAction<_ToggleFullscreenEditorIntent>(
                onInvoke: (_) {
                  unawaited(_toggleEditorFullscreen());
                  return null;
                },
              ),
              _ExitFullscreenEditorIntent:
                  CallbackAction<_ExitFullscreenEditorIntent>(
                onInvoke: (_) {
                  if (_isEditorFullscreen) {
                    unawaited(_setEditorFullscreen(false));
                  }
                  return null;
                },
              ),
              _FocusSearchIntent: CallbackAction<_FocusSearchIntent>(
                onInvoke: (_) {
                  if (_isEditorFullscreen) {
                    unawaited(_setEditorFullscreen(false));
                  }
                  _searchFocusNode.requestFocus();
                  return null;
                },
              ),
            },
            child: Focus(
              autofocus: true,
              child: ListenableBuilder(
                listenable: widget.viewModel,
                builder: (context, _) {
                  if (widget.viewModel.isLoading) {
                    return const Scaffold(
                      body: Center(child: CircularProgressIndicator()),
                    );
                  }

                  if (isWide) {
                    return _buildWideLayout(isThreePane: isThreePane);
                  }
                  return _buildCompactLayout();
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildWideLayout({required bool isThreePane}) {
    final vm = widget.viewModel;
    final selectedNote = vm.selectedNote;

    // Полноэкранный редактор на Windows (Ctrl+F): скрывает боковые панели и раскрывает полное меню Rich Text
    if (_isEditorFullscreen) {
      return Scaffold(
        body: SafeArea(
          child: NoteEditorPane(
            note: selectedNote,
            folder: vm.findFolderById(selectedNote?.folderId),
            hasUnsavedDraft: vm.hasUnsavedDraft,
            imageStorage: vm.imageStorage,
            userId: vm.currentUser?.id,
            isFullscreen: true,
            showFormattingBarByDefault: true,
            onToggleFullscreen: () => unawaited(_toggleEditorFullscreen()),
            onChanged: (note, title, content) {
              vm.scheduleSave(note: note, title: title, content: content);
            },
            onFlushSave: (note, title, content) async {
              await vm.saveImmediately(
                note: note,
                title: title,
                content: content,
              );
            },
            onMoveToFolder: (note) => unawaited(_showMoveToFolderDialog(note)),
            onDuplicate: (note) =>
                unawaited(_handleDuplicateNote(note, isWide: true)),
            onTogglePin: (note) => unawaited(vm.togglePin(note)),
            onDelete: (note) =>
                unawaited(_handleDeleteNote(note, isWide: true)),
          ),
        ),
      );
    }

    return Scaffold(
      key: _scaffoldKey,
      drawer: isThreePane
          ? null
          : Drawer(
              child: SafeArea(
                child: _buildFoldersSidebar(
                  closeDrawerOnSelect: true,
                  isWide: true,
                ),
              ),
            ),
      body: SafeArea(
        child: Row(
          children: [
            if (isThreePane) ...[
              SizedBox(
                width: 228,
                child: _buildFoldersSidebar(
                  closeDrawerOnSelect: false,
                  isWide: true,
                ),
              ),
              const VerticalDivider(width: 1),
            ],
            SizedBox(
              width: 310,
              child: Stack(
                children: [
                  NotesListPane(
                    headerTitle: vm.activeFolderTitle,
                    notes: vm.notes,
                    selectedNoteId: vm.selectedNoteId,
                    searchQuery: vm.searchQuery,
                    isWideLayout: true,
                    showFoldersMenuButton: !isThreePane,
                    onOpenFoldersDrawer: () =>
                        _scaffoldKey.currentState?.openDrawer(),
                    findFolderById: vm.findFolderById,
                    searchFocusNode: _searchFocusNode,
                    themeMode: vm.themeMode,
                    onToggleTheme: vm.toggleThemeMode,
                    onSearchChanged: (q) => unawaited(vm.setSearchQuery(q)),
                    onSelectNote: (note) => vm.selectNote(note.id),
                    onDuplicateNote: (note) =>
                        unawaited(_handleDuplicateNote(note, isWide: true)),
                    onMoveNoteToFolder: (note) =>
                        unawaited(_showMoveToFolderDialog(note)),
                    onTogglePin: (note) => unawaited(vm.togglePin(note)),
                    onDeleteNote: (note) =>
                        unawaited(_handleDeleteNote(note, isWide: true)),
                    onOpenSettings: () =>
                        unawaited(_openSyncSettings(isWide: true)),
                  ),
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: _buildFloatingButtons(isWide: true),
                  ),
                ],
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: NoteEditorPane(
                note: selectedNote,
                folder: vm.findFolderById(selectedNote?.folderId),
                hasUnsavedDraft: vm.hasUnsavedDraft,
                imageStorage: vm.imageStorage,
                userId: vm.currentUser?.id,
                isFullscreen: false,
                onToggleFullscreen: () => unawaited(_toggleEditorFullscreen()),
                onChanged: (note, title, content) {
                  vm.scheduleSave(note: note, title: title, content: content);
                },
                onFlushSave: (note, title, content) async {
                  await vm.saveImmediately(
                    note: note,
                    title: title,
                    content: content,
                  );
                },
                onMoveToFolder: (note) =>
                    unawaited(_showMoveToFolderDialog(note)),
                onDuplicate: (note) =>
                    unawaited(_handleDuplicateNote(note, isWide: true)),
                onTogglePin: (note) => unawaited(vm.togglePin(note)),
                onDelete: (note) =>
                    unawaited(_handleDeleteNote(note, isWide: true)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactLayout() {
    final vm = widget.viewModel;
    final selected = vm.selectedNote;

    if (_mobileShowingEditor && selected != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            setState(() => _mobileShowingEditor = false);
          }
        },
        child: Scaffold(
          body: SafeArea(
            child: NoteEditorPane(
              note: selected,
              folder: vm.findFolderById(selected.folderId),
              hasUnsavedDraft: vm.hasUnsavedDraft,
              imageStorage: vm.imageStorage,
              userId: vm.currentUser?.id,
              showBackButton: true,
              showFormattingBarByDefault: true,
              onBack: () => setState(() => _mobileShowingEditor = false),
              onChanged: (note, title, content) {
                vm.scheduleSave(note: note, title: title, content: content);
              },
              onFlushSave: (note, title, content) async {
                await vm.saveImmediately(
                  note: note,
                  title: title,
                  content: content,
                );
              },
              onMoveToFolder: (note) =>
                  unawaited(_showMoveToFolderDialog(note)),
              onDuplicate: (note) =>
                  unawaited(_handleDuplicateNote(note, isWide: false)),
              onTogglePin: (note) => unawaited(vm.togglePin(note)),
              onDelete: (note) =>
                  unawaited(_handleDeleteNote(note, isWide: false)),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      key: _scaffoldKey,
      drawer: Drawer(
        child: SafeArea(
          child: _buildFoldersSidebar(
            closeDrawerOnSelect: true,
            isWide: false,
          ),
        ),
      ),
      body: SafeArea(
        child: NotesListPane(
          headerTitle: vm.activeFolderTitle,
          notes: vm.notes,
          selectedNoteId: vm.selectedNoteId,
          searchQuery: vm.searchQuery,
          isWideLayout: false,
          showFoldersMenuButton: true,
          onOpenFoldersDrawer: () => _scaffoldKey.currentState?.openDrawer(),
          findFolderById: vm.findFolderById,
          searchFocusNode: _searchFocusNode,
          themeMode: vm.themeMode,
          onToggleTheme: vm.toggleThemeMode,
          onSearchChanged: (q) => unawaited(vm.setSearchQuery(q)),
          onSelectNote: (note) {
            vm.selectNote(note.id);
            setState(() => _mobileShowingEditor = true);
          },
          onDuplicateNote: (note) =>
              unawaited(_handleDuplicateNote(note, isWide: false)),
          onMoveNoteToFolder: (note) =>
              unawaited(_showMoveToFolderDialog(note)),
          onTogglePin: (note) => unawaited(vm.togglePin(note)),
          onDeleteNote: (note) =>
              unawaited(_handleDeleteNote(note, isWide: false)),
          onOpenSettings: () => unawaited(_openSyncSettings(isWide: false)),
        ),
      ),
      floatingActionButton: _buildFloatingButtons(isWide: false),
    );
  }
}
