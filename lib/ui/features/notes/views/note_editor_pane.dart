import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/note.dart';
import '../../../../domain/models/note_folder.dart';
import 'folders_sidebar.dart';

class NoteEditorPane extends StatefulWidget {
  const NoteEditorPane({
    super.key,
    required this.note,
    required this.folder,
    required this.hasUnsavedDraft,
    required this.onChanged,
    required this.onFlushSave,
    required this.onMoveToFolder,
    required this.onDuplicate,
    required this.onTogglePin,
    required this.onDelete,
    this.showBackButton = false,
    this.onBack,
  });

  final Note? note;
  final NoteFolder? folder;
  final bool hasUnsavedDraft;
  final void Function(Note note, String title, String content) onChanged;
  final Future<void> Function(Note note, String title, String content)
      onFlushSave;
  final ValueChanged<Note> onMoveToFolder;
  final ValueChanged<Note> onDuplicate;
  final ValueChanged<Note> onTogglePin;
  final ValueChanged<Note> onDelete;
  final bool showBackButton;
  final VoidCallback? onBack;

  @override
  State<NoteEditorPane> createState() => _NoteEditorPaneState();
}

class _NoteEditorPaneState extends State<NoteEditorPane> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  String? _loadedNoteId;
  DateTime? _loadedUpdatedAt;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _contentController = TextEditingController();
    _syncControllersFromNote(widget.note);
  }

  @override
  void didUpdateWidget(covariant NoteEditorPane oldWidget) {
    super.didUpdateWidget(oldWidget);

    final oldNote = oldWidget.note;
    final newNote = widget.note;

    if (oldNote != null &&
        oldNote.id != newNote?.id &&
        (oldNote.title != _titleController.text ||
            oldNote.content != _contentController.text)) {
      widget.onFlushSave(
        oldNote,
        _titleController.text,
        _contentController.text,
      );
    }

    if (newNote == null) {
      _loadedNoteId = null;
      _loadedUpdatedAt = null;
      _titleController.clear();
      _contentController.clear();
      return;
    }

    final switchedNote = _loadedNoteId != newNote.id;
    final updatedFromRemote = _loadedNoteId == newNote.id &&
        !widget.hasUnsavedDraft &&
        _loadedUpdatedAt != newNote.updatedAt &&
        (_titleController.text != newNote.title ||
            _contentController.text != newNote.content);

    if (switchedNote || updatedFromRemote) {
      _syncControllersFromNote(newNote);
    } else {
      _loadedUpdatedAt = newNote.updatedAt;
    }
  }

  void _syncControllersFromNote(Note? note) {
    _loadedNoteId = note?.id;
    _loadedUpdatedAt = note?.updatedAt;
    _titleController.text = note?.title ?? '';
    _contentController.text = note?.content ?? '';
  }

  @override
  void dispose() {
    final activeNote = widget.note;
    if (activeNote != null &&
        (activeNote.title != _titleController.text ||
            activeNote.content != _contentController.text)) {
      widget.onFlushSave(
        activeNote,
        _titleController.text,
        _contentController.text,
      );
    }
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _handleTextChanged() {
    final note = widget.note;
    if (note == null) return;
    setState(() {});
    widget.onChanged(note, _titleController.text, _contentController.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final note = widget.note;

    if (note == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.edit_note_rounded,
                size: 64,
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
              ),
              const SizedBox(height: 12),
              Text(
                'Выбери файл или создай новый',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Ctrl+N — новый файл   •   Ctrl+S — синхронизировать',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final charCount = _contentController.text.length;
    final wordCount = _contentController.text.trim().isEmpty
        ? 0
        : _contentController.text.trim().split(RegExp(r'\s+')).length;

    return Column(
      children: [
        // Верхняя панель редактора
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
          ),
          child: Row(
            children: [
              if (widget.showBackButton)
                IconButton(
                  tooltip: 'Назад к файлам',
                  onPressed: () async {
                    await widget.onFlushSave(
                      note,
                      _titleController.text,
                      _contentController.text,
                    );
                    widget.onBack?.call();
                  },
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      // Кликабельная плашка папки
                      Flexible(
                        child: ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(
                            widget.folder != null
                                ? Icons.folder_rounded
                                : Icons.folder_open_rounded,
                            size: 15,
                            color: widget.folder != null
                                ? parseFolderColor(widget.folder!.colorHex)
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          label: Text(
                            widget.folder?.name ?? 'Без папки',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onPressed: () => widget.onMoveToFolder(note),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Icon(
                        widget.hasUnsavedDraft
                            ? Icons.edit_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 14,
                        color: widget.hasUnsavedDraft
                            ? Colors.orange
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          widget.hasUnsavedDraft
                              ? 'Сохранение...'
                              : DateFormat('dd.MM, HH:mm')
                                  .format(note.updatedAt.toLocal()),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Дублировать файл',
                onPressed: () => widget.onDuplicate(note),
                icon: const Icon(Icons.file_copy_outlined, size: 20),
              ),
              IconButton(
                tooltip: note.isPinned ? 'Открепить' : 'Закрепить',
                onPressed: () => widget.onTogglePin(note),
                icon: Icon(
                  note.isPinned
                      ? Icons.push_pin_rounded
                      : Icons.push_pin_outlined,
                  color: note.isPinned ? theme.colorScheme.primary : null,
                ),
              ),
              IconButton(
                tooltip: 'Удалить файл',
                onPressed: () => widget.onDelete(note),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ),
        ),

        // Рабочая область текста
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
                child: Column(
                  children: [
                    TextField(
                      controller: _titleController,
                      onChanged: (_) => _handleTextChanged(),
                      textCapitalization: TextCapitalization.sentences,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Название файла',
                        filled: false,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: TextField(
                        controller: _contentController,
                        onChanged: (_) => _handleTextChanged(),
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        keyboardType: TextInputType.multiline,
                        textCapitalization: TextCapitalization.sentences,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          height: 1.55,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Начни писать текст...',
                          filled: false,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Нижняя строка со счётчиком слов и статусом
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Слов: $wordCount  •  Символов: $charCount',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  note.isDirty ? 'Сохранено локально' : 'В облаке',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: note.isDirty
                        ? Colors.orange.shade700
                        : Colors.green.shade600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
