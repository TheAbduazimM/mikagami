import 'dart:async';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/image_storage_service.dart';
import '../../../../data/services/window_fullscreen_service.dart';
import '../../../../domain/models/note.dart';
import '../../../../domain/models/note_folder.dart';
import '../widgets/note_image_widgets.dart';
import '../widgets/rich_formatting_bar.dart';
import '../widgets/rich_note_controller.dart';
import '../widgets/rich_note_preview.dart';
import 'folders_sidebar.dart';

class _BoldIntent extends Intent {
  const _BoldIntent();
}

class _ItalicIntent extends Intent {
  const _ItalicIntent();
}

class _UnderlineIntent extends Intent {
  const _UnderlineIntent();
}

class _StrikeIntent extends Intent {
  const _StrikeIntent();
}

class _SmartPasteIntent extends Intent {
  const _SmartPasteIntent();
}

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
    this.imageStorage,
    this.userId,
    this.showBackButton = false,
    this.onBack,
    this.isFullscreen = false,
    this.onToggleFullscreen,
    this.showFormattingBarByDefault = false,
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
  final ImageStorageService? imageStorage;
  final String? userId;
  final bool showBackButton;
  final VoidCallback? onBack;
  final bool isFullscreen;
  final VoidCallback? onToggleFullscreen;
  final bool showFormattingBarByDefault;

  @override
  State<NoteEditorPane> createState() => _NoteEditorPaneState();
}

class _NoteEditorPaneState extends State<NoteEditorPane> {
  late final TextEditingController _titleController;
  late final RichNoteEditingController _contentController;
  late final UndoHistoryController _undoController;
  late final FocusNode _contentFocusNode;
  StreamSubscription<List<String>>? _dropSub;

  String? _loadedNoteId;
  DateTime? _loadedUpdatedAt;

  bool _isPreviewMode = false;
  late bool _showFormattingBar;

  ImageStorageService get _imageStorage =>
      widget.imageStorage ?? ImageStorageService();

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _contentController = RichNoteEditingController();
    _undoController = UndoHistoryController();
    _contentFocusNode = FocusNode();
    _showFormattingBar =
        widget.isFullscreen || widget.showFormattingBarByDefault;
    _syncControllersFromNote(widget.note);

    _dropSub = WindowFullscreenService.onFilesDropped.listen((paths) {
      unawaited(_handleDroppedFiles(paths));
    });
  }

  @override
  void didUpdateWidget(covariant NoteEditorPane oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (!oldWidget.isFullscreen && widget.isFullscreen) {
      _showFormattingBar = true;
      _isPreviewMode = false;
    }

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
    unawaited(_dropSub?.cancel());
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
    _undoController.dispose();
    _contentFocusNode.dispose();
    super.dispose();
  }

  void _handleTextChanged() {
    final note = widget.note;
    if (note == null) return;
    setState(() {});
    widget.onChanged(note, _titleController.text, _contentController.text);
  }

  void _insertImageSnippets(List<String> snippets) {
    if (snippets.isEmpty || widget.note == null) return;
    final current = _contentController.text;
    final needsLeadingNewline =
        current.isNotEmpty && !current.endsWith('\n');
    final joined = snippets.join('\n');
    final prefix = needsLeadingNewline ? '\n' : '';
    _contentController.insertText('$prefix$joined\n');
    _handleTextChanged();
  }

  Future<void> _pickAndInsertImages() async {
    if (widget.note == null) return;
    try {
      final snippets = await NoteImagePickerHelper.pickImages(
        context,
        imageStorage: _imageStorage,
        userId: widget.userId,
      );
      if (!mounted || snippets.isEmpty) return;
      _insertImageSnippets(snippets);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось добавить картинку: $error')),
      );
    }
  }

  Future<void> _handleDroppedFiles(List<String> paths) async {
    if (!mounted || widget.note == null || paths.isEmpty) return;
    final snippets = <String>[];
    for (final path in paths) {
      try {
        final snippet = await _imageStorage.saveImageFile(
          path,
          userId: widget.userId,
        );
        snippets.add(snippet);
      } catch (_) {
        // Пропускаем повреждённый или недоступный файл
      }
    }
    if (!mounted || snippets.isEmpty) return;
    _insertImageSnippets(snippets);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            snippets.length == 1
                ? 'Картинка добавлена в заметку'
                : 'Добавлено картинок: ${snippets.length}',
          ),
        ),
      );
  }

  /// Умная вставка (Ctrl+V на ПК или «Вставить» на Android/Windows):
  /// сначала проверяет наличие изображения в буфере обмена, иначе вставляет обычный текст.
  Future<void> _handleSmartPaste({
    VoidCallback? fallbackTextPaste,
  }) async {
    if (widget.note == null || _isPreviewMode) return;

    final clipImage = await WindowFullscreenService.getClipboardImage();
    if (clipImage != null) {
      final snippet = await _imageStorage.saveImageBytes(
        clipImage.bytes,
        extension: clipImage.extension,
        userId: widget.userId,
      );
      if (mounted) {
        _insertImageSnippets([snippet]);
      }
      return;
    }

    if (fallbackTextPaste != null) {
      fallbackTextPaste();
      return;
    }

    final clipText = await Clipboard.getData(Clipboard.kTextPlain);
    final text = clipText?.text;
    if (text != null && text.isNotEmpty && mounted) {
      _contentController.insertText(text);
      _handleTextChanged();
    }
  }

  /// Вставка картинок из клавиатуры Android (Gboard / Samsung Keyboard clipboard).
  Future<void> _handleKeyboardInsertedImage(
    KeyboardInsertedContent content,
  ) async {
    final data = content.data;
    if (data == null || data.isEmpty || widget.note == null) return;
    final mime = content.mimeType.toLowerCase();
    final ext = mime.contains('jpeg') || mime.contains('jpg')
        ? 'jpg'
        : mime.contains('webp')
            ? 'webp'
            : mime.contains('gif')
                ? 'gif'
                : 'png';
    final snippet = await _imageStorage.saveImageBytes(
      data,
      extension: ext,
      userId: widget.userId,
    );
    if (mounted) {
      _insertImageSnippets([snippet]);
    }
  }

  void _removeImage(String fileName) {
    final updated = ImageStorageService.removeImageReference(
      _contentController.text,
      fileName,
    );
    _contentController.text = updated;
    _handleTextChanged();
  }

  void _toggleCheckboxInPreview(int lineIndex) {
    final lines = _contentController.text.split('\n');
    if (lineIndex < 0 || lineIndex >= lines.length) return;
    final line = lines[lineIndex];
    if (line.startsWith('- [ ] ')) {
      lines[lineIndex] = '- [x] ${line.substring(6)}';
    } else if (line.startsWith('- [x] ') || line.startsWith('- [X] ')) {
      lines[lineIndex] = '- [ ] ${line.substring(6)}';
    } else {
      return;
    }
    _contentController.text = lines.join('\n');
    _handleTextChanged();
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
                'Ctrl+N — новый файл   •   Ctrl+F — полноэкранный редактор   •   Ctrl+S — синхронизация',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final attachedImages =
        ImageStorageService.extractImageFileNames(_contentController.text);
    final charCount = _contentController.text.length;
    final wordCount = _contentController.text.trim().isEmpty
        ? 0
        : _contentController.text.trim().split(RegExp(r'\s+')).length;

    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyB, control: true): _BoldIntent(),
        SingleActivator(LogicalKeyboardKey.keyI, control: true): _ItalicIntent(),
        SingleActivator(LogicalKeyboardKey.keyU, control: true):
            _UnderlineIntent(),
        SingleActivator(
          LogicalKeyboardKey.keyX,
          control: true,
          shift: true,
        ): _StrikeIntent(),
        SingleActivator(LogicalKeyboardKey.keyV, control: true):
            _SmartPasteIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _BoldIntent: CallbackAction<_BoldIntent>(
            onInvoke: (_) {
              if (!_isPreviewMode) {
                _contentController.toggleWrap('**');
                _handleTextChanged();
              }
              return null;
            },
          ),
          _ItalicIntent: CallbackAction<_ItalicIntent>(
            onInvoke: (_) {
              if (!_isPreviewMode) {
                _contentController.toggleWrap('*');
                _handleTextChanged();
              }
              return null;
            },
          ),
          _UnderlineIntent: CallbackAction<_UnderlineIntent>(
            onInvoke: (_) {
              if (!_isPreviewMode) {
                _contentController.toggleWrap('__');
                _handleTextChanged();
              }
              return null;
            },
          ),
          _StrikeIntent: CallbackAction<_StrikeIntent>(
            onInvoke: (_) {
              if (!_isPreviewMode) {
                _contentController.toggleWrap('~~');
                _handleTextChanged();
              }
              return null;
            },
          ),
          _SmartPasteIntent: CallbackAction<_SmartPasteIntent>(
            onInvoke: (_) {
              if (_contentFocusNode.hasFocus) {
                unawaited(_handleSmartPaste());
              }
              return null;
            },
          ),
        },
        child: Column(
          children: [
            // Верхняя панель редактора
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.45,
                    ),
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
                          const SizedBox(width: 8),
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
                  // Кнопка «Добавить картинку»
                  IconButton(
                    tooltip: 'Добавить картинку',
                    onPressed: () => unawaited(_pickAndInsertImages()),
                    icon: const Icon(Icons.add_photo_alternate_outlined, size: 21),
                  ),
                  // Переключатель панели Rich Text форматирования
                  IconButton(
                    tooltip: _showFormattingBar
                        ? 'Скрыть панель форматирования'
                        : 'Панель форматирования Rich Text',
                    onPressed: () => setState(() {
                      _showFormattingBar = !_showFormattingBar;
                      if (_showFormattingBar) _isPreviewMode = false;
                    }),
                    icon: Icon(
                      Icons.text_format_rounded,
                      color: _showFormattingBar && !_isPreviewMode
                          ? theme.colorScheme.primary
                          : null,
                    ),
                  ),
                  // Режим чтения / редактирования
                  IconButton(
                    tooltip: _isPreviewMode
                        ? 'Режим редактирования'
                        : 'Режим чтения (Rich Preview)',
                    onPressed: () =>
                        setState(() => _isPreviewMode = !_isPreviewMode),
                    icon: Icon(
                      _isPreviewMode
                          ? Icons.edit_outlined
                          : Icons.visibility_outlined,
                      size: 20,
                      color: _isPreviewMode ? theme.colorScheme.primary : null,
                    ),
                  ),
                  // Полноэкранный режим редактора (Ctrl+F)
                  if (widget.onToggleFullscreen != null)
                    IconButton(
                      tooltip: widget.isFullscreen
                          ? 'Выйти из полноэкранного режима (Ctrl+F / Esc)'
                          : 'Полноэкранный редактор (Ctrl+F)',
                      onPressed: widget.onToggleFullscreen,
                      icon: Icon(
                        widget.isFullscreen
                            ? Icons.close_fullscreen_rounded
                            : Icons.open_in_full_rounded,
                        size: 20,
                        color: widget.isFullscreen
                            ? theme.colorScheme.primary
                            : null,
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

            // Рабочая область редактора или Rich-просмотра
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: widget.isFullscreen ? 920 : 780,
                  ),
                  child: _isPreviewMode
                      ? RichNotePreview(
                          title: _titleController.text,
                          content: _contentController.text,
                          imageStorage: _imageStorage,
                          userId: widget.userId,
                          onToggleCheckboxLine: _toggleCheckboxInPreview,
                        )
                      : Column(
                          children: [
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  24,
                                  20,
                                  24,
                                  8,
                                ),
                                child: Column(
                                  children: [
                                    TextField(
                                      controller: _titleController,
                                      onChanged: (_) => _handleTextChanged(),
                                      textCapitalization:
                                          TextCapitalization.sentences,
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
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
                                        focusNode: _contentFocusNode,
                                        undoController: _undoController,
                                        onChanged: (_) => _handleTextChanged(),
                                        maxLines: null,
                                        expands: true,
                                        textAlignVertical:
                                            TextAlignVertical.top,
                                        keyboardType: TextInputType.multiline,
                                        textCapitalization:
                                            TextCapitalization.sentences,
                                        contentInsertionConfiguration:
                                            ContentInsertionConfiguration(
                                          allowedMimeTypes: const [
                                            'image/png',
                                            'image/jpeg',
                                            'image/webp',
                                            'image/gif',
                                          ],
                                          onContentInserted: (content) {
                                            unawaited(
                                              _handleKeyboardInsertedImage(
                                                content,
                                              ),
                                            );
                                          },
                                        ),
                                        contextMenuBuilder: (
                                          menuContext,
                                          editableTextState,
                                        ) {
                                          final items = editableTextState
                                              .contextMenuButtonItems
                                              .map((item) {
                                            if (item.type ==
                                                ContextMenuButtonType.paste) {
                                              final orig = item.onPressed;
                                              return ContextMenuButtonItem(
                                                type:
                                                    ContextMenuButtonType.paste,
                                                label: item.label,
                                                onPressed: () {
                                                  editableTextState
                                                      .hideToolbar();
                                                  unawaited(
                                                    _handleSmartPaste(
                                                      fallbackTextPaste: orig,
                                                    ),
                                                  );
                                                },
                                              );
                                            }
                                            return item;
                                          }).toList();

                                          // Если ОС скрыла кнопку «Вставить» (например, в буфере только картинка без текста) — добавляем её явно!
                                          final hasPaste = items.any(
                                            (i) =>
                                                i.type ==
                                                ContextMenuButtonType.paste,
                                          );
                                          if (!hasPaste) {
                                            items.insert(
                                              0,
                                              ContextMenuButtonItem(
                                                type:
                                                    ContextMenuButtonType.paste,
                                                label: 'Вставить',
                                                onPressed: () {
                                                  editableTextState
                                                      .hideToolbar();
                                                  unawaited(_handleSmartPaste());
                                                },
                                              ),
                                            );
                                          }

                                          return AdaptiveTextSelectionToolbar
                                              .buttonItems(
                                            anchors: editableTextState
                                                .contextMenuAnchors,
                                            buttonItems: items,
                                          );
                                        },
                                        style:
                                            theme.textTheme.bodyLarge?.copyWith(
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

                            // Лента миниатюр прикреплённых картинок прямо в редакторе
                            if (attachedImages.isNotEmpty)
                              NoteImagesGalleryStrip(
                                imageFileNames: attachedImages,
                                imageStorage: _imageStorage,
                                userId: widget.userId,
                                onRemoveImage: _removeImage,
                              ),
                          ],
                        ),
                ),
              ),
            ),

            // Плавающая Telegram-панель Rich Text
            if (_showFormattingBar && !_isPreviewMode)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Center(
                  child: RichFormattingBar(
                    controller: _contentController,
                    undoController: _undoController,
                    onTextModified: _handleTextChanged,
                    onAddImage: () => unawaited(_pickAndInsertImages()),
                  ),
                ),
              ),

            // Нижняя строка со счётчиком слов и статусом
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.35,
                    ),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      attachedImages.isEmpty
                          ? 'Слов: $wordCount  •  Символов: $charCount'
                          : 'Слов: $wordCount  •  Символов: $charCount  •  Фото: ${attachedImages.length}',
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
        ),
      ),
    );
  }
}
