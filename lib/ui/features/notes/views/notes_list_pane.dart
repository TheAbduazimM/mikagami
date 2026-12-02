import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/note.dart';
import '../../../../domain/models/note_folder.dart';
import 'folders_sidebar.dart';

class NotesListPane extends StatefulWidget {
  const NotesListPane({
    super.key,
    required this.headerTitle,
    required this.notes,
    required this.selectedNoteId,
    required this.searchQuery,
    required this.isWideLayout,
    required this.showFoldersMenuButton,
    required this.findFolderById,
    required this.onSearchChanged,
    required this.onSelectNote,
    required this.onDuplicateNote,
    required this.onMoveNoteToFolder,
    required this.onTogglePin,
    required this.onDeleteNote,
    required this.onOpenSettings,
    required this.onToggleTheme,
    required this.themeMode,
    this.onOpenFoldersDrawer,
    this.searchFocusNode,
  });

  final String headerTitle;
  final List<Note> notes;
  final String? selectedNoteId;
  final String searchQuery;
  final bool isWideLayout;
  final bool showFoldersMenuButton;
  final NoteFolder? Function(String? folderId) findFolderById;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<Note> onSelectNote;
  final ValueChanged<Note> onDuplicateNote;
  final ValueChanged<Note> onMoveNoteToFolder;
  final ValueChanged<Note> onTogglePin;
  final ValueChanged<Note> onDeleteNote;
  final VoidCallback onOpenSettings;
  final VoidCallback onToggleTheme;
  final ThemeMode themeMode;
  final VoidCallback? onOpenFoldersDrawer;
  final FocusNode? searchFocusNode;

  @override
  State<NotesListPane> createState() => _NotesListPaneState();
}

class _NotesListPaneState extends State<NotesListPane> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.searchQuery);
  }

  @override
  void didUpdateWidget(covariant NotesListPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != _searchController.text) {
      _searchController.text = widget.searchQuery;
      _searchController.selection = TextSelection.fromPosition(
        TextPosition(offset: _searchController.text.length),
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pinned = widget.notes.where((n) => n.isPinned).toList();
    final others = widget.notes.where((n) => !n.isPinned).toList();

    return Column(
      children: [
        // Заголовок активной папки и быстрые действия
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 6),
          child: Row(
            children: [
              if (widget.showFoldersMenuButton)
                IconButton(
                  tooltip: 'Папки и аккаунт',
                  onPressed: widget.onOpenFoldersDrawer,
                  icon: const Icon(Icons.menu_rounded),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(left: 4, right: 8),
                  child: Icon(
                    Icons.sticky_note_2_rounded,
                    color: theme.colorScheme.primary,
                    size: 22,
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.headerTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      'Файлов: ${widget.notes.length}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: _themeTooltip(widget.themeMode),
                onPressed: widget.onToggleTheme,
                icon: Icon(_themeIcon(widget.themeMode), size: 20),
              ),
              IconButton(
                tooltip: 'Аккаунт',
                onPressed: widget.onOpenSettings,
                icon: const Icon(Icons.account_circle_outlined, size: 22),
              ),
            ],
          ),
        ),

        // Строка поиска
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: TextField(
            controller: _searchController,
            focusNode: widget.searchFocusNode,
            onChanged: widget.onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Поиск по файлам...',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: widget.searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: 'Очистить поиск',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        widget.onSearchChanged('');
                      },
                    )
                  : null,
            ),
          ),
        ),

        const Divider(height: 1),

        // Список файлов-заметок
        Expanded(
          child: widget.notes.isEmpty
              ? _EmptyNotesPlaceholder(
                  isSearching: widget.searchQuery.isNotEmpty,
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 140),
                  children: [
                    if (pinned.isNotEmpty) ...[
                      _SectionLabel(label: 'Закреплённые (${pinned.length})'),
                      for (final note in pinned)
                        _NoteListTile(
                          note: note,
                          folder: widget.findFolderById(note.folderId),
                          isSelected:
                              widget.isWideLayout &&
                              widget.selectedNoteId == note.id,
                          onTap: () => widget.onSelectNote(note),
                          onTogglePin: () => widget.onTogglePin(note),
                          onDuplicate: () => widget.onDuplicateNote(note),
                          onMoveToFolder: () => widget.onMoveNoteToFolder(note),
                          onDelete: () => widget.onDeleteNote(note),
                        ),
                      const SizedBox(height: 10),
                    ],
                    if (others.isNotEmpty) ...[
                      if (pinned.isNotEmpty)
                        _SectionLabel(label: 'Файлы (${others.length})'),
                      for (final note in others)
                        _NoteListTile(
                          note: note,
                          folder: widget.findFolderById(note.folderId),
                          isSelected:
                              widget.isWideLayout &&
                              widget.selectedNoteId == note.id,
                          onTap: () => widget.onSelectNote(note),
                          onTogglePin: () => widget.onTogglePin(note),
                          onDuplicate: () => widget.onDuplicateNote(note),
                          onMoveToFolder: () => widget.onMoveNoteToFolder(note),
                          onDelete: () => widget.onDeleteNote(note),
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  IconData _themeIcon(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.system => Icons.brightness_auto_rounded,
      ThemeMode.dark => Icons.dark_mode_rounded,
      ThemeMode.light => Icons.light_mode_rounded,
    };
  }

  String _themeTooltip(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.system => 'Тема: системная',
      ThemeMode.dark => 'Тема: тёмная',
      ThemeMode.light => 'Тема: светлая',
    };
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
      child: Text(
        label.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _NoteListTile extends StatelessWidget {
  const _NoteListTile({
    required this.note,
    required this.folder,
    required this.isSelected,
    required this.onTap,
    required this.onTogglePin,
    required this.onDuplicate,
    required this.onMoveToFolder,
    required this.onDelete,
  });

  final Note note;
  final NoteFolder? folder;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onDuplicate;
  final VoidCallback onMoveToFolder;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedBg =
        theme.colorScheme.primaryContainer.withValues(alpha: 0.55);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: isSelected ? selectedBg : theme.cardTheme.color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isSelected
                ? theme.colorScheme.primary.withValues(alpha: 0.5)
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (note.isPinned) ...[
                      Icon(
                        Icons.push_pin_rounded,
                        size: 14,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 5),
                    ],
                    Expanded(
                      child: Text(
                        note.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (note.isDirty)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Tooltip(
                          message: 'Ожидает синхронизации',
                          child: Icon(
                            Icons.circle,
                            size: 7,
                            color: Colors.orange.shade600,
                          ),
                        ),
                      ),
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      tooltip: 'Действия с файлом',
                      onSelected: (action) {
                        if (action == 'pin') onTogglePin();
                        if (action == 'move') onMoveToFolder();
                        if (action == 'duplicate') onDuplicate();
                        if (action == 'delete') onDelete();
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'pin',
                          child: Row(
                            children: [
                              Icon(
                                note.isPinned
                                    ? Icons.push_pin_outlined
                                    : Icons.push_pin_rounded,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Text(note.isPinned ? 'Открепить' : 'Закрепить'),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'move',
                          child: Row(
                            children: [
                              Icon(Icons.drive_file_move_outlined, size: 18),
                              SizedBox(width: 10),
                              Text('Переместить в папку'),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'duplicate',
                          child: Row(
                            children: [
                              Icon(Icons.file_copy_outlined, size: 18),
                              SizedBox(width: 10),
                              Text('Дублировать файл'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: theme.colorScheme.error,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Удалить',
                                style: TextStyle(color: theme.colorScheme.error),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  note.previewText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _formatTimestamp(note.updatedAt),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.75,
                          ),
                        ),
                      ),
                    ),
                    if (folder != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: parseFolderColor(folder!.colorHex)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.folder_rounded,
                              size: 11,
                              color: parseFolderColor(folder!.colorHex),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              folder!.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: parseFolderColor(folder!.colorHex),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatTimestamp(DateTime utcTime) {
    final local = utcTime.toLocal();
    final now = DateTime.now();
    final isToday =
        local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;

    if (isToday) {
      return 'Сегодня, ${DateFormat('HH:mm').format(local)}';
    }
    return DateFormat('dd.MM.yyyy, HH:mm').format(local);
  }
}

class _EmptyNotesPlaceholder extends StatelessWidget {
  const _EmptyNotesPlaceholder({required this.isSearching});

  final bool isSearching;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSearching
                  ? Icons.search_off_rounded
                  : Icons.note_alt_outlined,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              isSearching ? 'Ничего не найдено' : 'Пока нет файлов',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isSearching
                  ? 'Попробуй изменить поисковый запрос.'
                  : 'Нажми на кнопку внизу справа, чтобы создать первый файл.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
