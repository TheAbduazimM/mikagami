import 'package:material_ui/material_ui.dart';

import 'rich_note_controller.dart';

const List<String> _quickEmojis = [
  '😊', '🔥', '✅', '⭐', '💡', '📌', '📝', '🎯',
  '🚀', '❤️', '👍', '⚡', '📅', '📎', '🔗', '✨',
  '🎉', '🤔', '❗', '📁', '💻', '📱', '🔔', '🧠',
];

/// Плавающая панель форматирования Rich Text в стиле Telegram (3 скруглённые капсулы).
class RichFormattingBar extends StatelessWidget {
  const RichFormattingBar({
    super.key,
    required this.controller,
    required this.undoController,
    required this.onTextModified,
    this.onAddImage,
  });

  final RichNoteEditingController controller;
  final UndoHistoryController undoController;
  final VoidCallback onTextModified;
  final VoidCallback? onAddImage;

  void _apply(VoidCallback action) {
    action();
    onTextModified();
  }

  Future<void> _showLinkDialog(BuildContext context) async {
    final sel = controller.selection;
    final initialText = sel.isValid && !sel.isCollapsed
        ? controller.text.substring(sel.start, sel.end)
        : '';
    final labelCtrl = TextEditingController(text: initialText);
    final urlCtrl = TextEditingController(text: 'https://');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Вставить ссылку'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: labelCtrl,
              autofocus: initialText.isEmpty,
              decoration: const InputDecoration(
                labelText: 'Текст ссылки',
                hintText: 'Например: Документация',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlCtrl,
              autofocus: initialText.isNotEmpty,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'URL',
                hintText: 'https://example.com',
              ),
              onSubmitted: (_) => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Вставить'),
          ),
        ],
      ),
    );

    final label = labelCtrl.text;
    final url = urlCtrl.text.trim();
    labelCtrl.dispose();
    urlCtrl.dispose();

    if (confirmed == true && url.isNotEmpty) {
      _apply(() => controller.insertLink(label: label, url: url));
    }
  }

  Future<void> _showEmojiPicker(BuildContext context) async {
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Эмодзи',
                  style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final emoji in _quickEmojis)
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => Navigator.of(ctx).pop(emoji),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(emoji, style: const TextStyle(fontSize: 22)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (selected != null) {
      _apply(() => controller.insertText(selected));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final pillColor = isDark ? const Color(0xFF1F232D) : Colors.white;
    final borderColor = theme.colorScheme.outlineVariant.withValues(
      alpha: isDark ? 0.35 : 0.55,
    );
    final shadowColor = Colors.black.withValues(alpha: isDark ? 0.30 : 0.08);

    BoxDecoration pillDecoration({bool isCircle = false}) => BoxDecoration(
          color: pillColor,
          shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: isCircle ? null : BorderRadius.circular(28),
          border: Border.all(color: borderColor),
          boxShadow: [
            BoxShadow(
              color: shadowColor,
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Капсула 1: Undo / Redo
          ValueListenableBuilder<UndoHistoryValue>(
            valueListenable: undoController,
            builder: (context, undoValue, _) {
              return Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: pillDecoration(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Отменить (Ctrl+Z)',
                      visualDensity: VisualDensity.compact,
                      onPressed: undoValue.canUndo
                          ? () {
                              undoController.undo();
                              onTextModified();
                            }
                          : null,
                      icon: const Icon(Icons.undo_rounded, size: 20),
                    ),
                    IconButton(
                      tooltip: 'Повторить (Ctrl+Y)',
                      visualDensity: VisualDensity.compact,
                      onPressed: undoValue.canRedo
                          ? () {
                              undoController.redo();
                              onTextModified();
                            }
                          : null,
                      icon: const Icon(Icons.redo_rounded, size: 20),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(width: 8),

          // Капсула 2: Форматирование текста (Aa, B, I, U, Списки, Таблица, Ссылка, Σ Код/Формула)
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: pillDecoration(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Aa — заголовки и стили абзаца
                PopupMenuButton<String>(
                  tooltip: 'Стиль текста (Заголовки / Цитата)',
                  onSelected: (value) {
                    switch (value) {
                      case 'normal':
                        _apply(() => controller.toggleLinePrefix(''));
                      case 'h1':
                        _apply(() => controller.toggleLinePrefix('# '));
                      case 'h2':
                        _apply(() => controller.toggleLinePrefix('## '));
                      case 'h3':
                        _apply(() => controller.toggleLinePrefix('### '));
                      case 'quote':
                        _apply(() => controller.toggleLinePrefix('> '));
                      case 'strike':
                        _apply(() => controller.toggleWrap('~~'));
                      case 'spoiler':
                        _apply(() => controller.toggleWrap('||'));
                    }
                  },
                  itemBuilder: (ctx) => const [
                    PopupMenuItem(value: 'normal', child: Text('Обычный текст')),
                    PopupMenuItem(
                      value: 'h1',
                      child: Text(
                        'Заголовок 1',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'h2',
                      child: Text(
                        'Заголовок 2',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'h3',
                      child: Text(
                        'Заголовок 3',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                    PopupMenuDivider(),
                    PopupMenuItem(value: 'quote', child: Text('Цитата (>)')),
                    PopupMenuItem(value: 'strike', child: Text('Зачёркнутый (~~)')),
                    PopupMenuItem(value: 'spoiler', child: Text('Спойлер (||)')),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Text(
                      'Aa',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),

                // B — жирный
                _PillTextButton(
                  tooltip: 'Жирный (Ctrl+B)',
                  label: 'B',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  onPressed: () => _apply(() => controller.toggleWrap('**')),
                ),

                // I — курсив
                _PillTextButton(
                  tooltip: 'Курсив (Ctrl+I)',
                  label: 'I',
                  style: const TextStyle(
                    fontStyle: FontStyle.italic,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                  onPressed: () => _apply(() => controller.toggleWrap('*')),
                ),

                // U — подчёркнутый
                _PillTextButton(
                  tooltip: 'Подчёркнутый (Ctrl+U)',
                  label: 'U',
                  style: const TextStyle(
                    decoration: TextDecoration.underline,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                  onPressed: () => _apply(() => controller.toggleWrap('__')),
                ),

                // Списки (маркированный / нумерованный / чек-лист)
                PopupMenuButton<String>(
                  tooltip: 'Списки и чек-лист',
                  icon: const Icon(Icons.format_list_bulleted_rounded, size: 20),
                  onSelected: (value) {
                    switch (value) {
                      case 'bullet':
                        _apply(() => controller.toggleLinePrefix('- '));
                      case 'numbered':
                        _apply(() => controller.toggleLinePrefix('1. '));
                      case 'checklist':
                        _apply(() => controller.toggleLinePrefix('- [ ] '));
                    }
                  },
                  itemBuilder: (ctx) => const [
                    PopupMenuItem(
                      value: 'bullet',
                      child: Row(
                        children: [
                          Icon(Icons.format_list_bulleted_rounded, size: 18),
                          SizedBox(width: 10),
                          Text('Маркированный список'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'numbered',
                      child: Row(
                        children: [
                          Icon(Icons.format_list_numbered_rounded, size: 18),
                          SizedBox(width: 10),
                          Text('Нумерованный список'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'checklist',
                      child: Row(
                        children: [
                          Icon(Icons.check_box_outlined, size: 18),
                          SizedBox(width: 10),
                          Text('Чек-лист задач'),
                        ],
                      ),
                    ),
                  ],
                ),

                // Таблица
                IconButton(
                  tooltip: 'Вставить таблицу',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _apply(() => controller.insertTable()),
                  icon: const Icon(Icons.table_chart_outlined, size: 20),
                ),

                // Ссылка
                IconButton(
                  tooltip: 'Вставить ссылку (Ctrl+K)',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _showLinkDialog(context),
                  icon: const Icon(Icons.link_rounded, size: 20),
                ),

                // Картинка (Галерея / Камера на Android, Файлы / Drag&Drop / Ctrl+V на ПК)
                if (onAddImage != null)
                  IconButton(
                    tooltip: 'Добавить картинку',
                    visualDensity: VisualDensity.compact,
                    onPressed: onAddImage,
                    icon: const Icon(Icons.image_outlined, size: 20),
                  ),

                // Код / Формула (Σ) / Разделитель
                PopupMenuButton<String>(
                  tooltip: 'Код, формула и разделитель',
                  icon: const Icon(Icons.functions_rounded, size: 20),
                  onSelected: (value) {
                    switch (value) {
                      case 'inline_code':
                        _apply(() => controller.toggleWrap('`'));
                      case 'code_block':
                        _apply(() => controller.insertCodeBlock());
                      case 'formula':
                        _apply(() => controller.toggleWrap(r'$$'));
                      case 'divider':
                        _apply(() => controller.insertDivider());
                    }
                  },
                  itemBuilder: (ctx) => const [
                    PopupMenuItem(
                      value: 'inline_code',
                      child: Row(
                        children: [
                          Icon(Icons.code_rounded, size: 18),
                          SizedBox(width: 10),
                          Text('Моноширинный код (`)'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'code_block',
                      child: Row(
                        children: [
                          Icon(Icons.integration_instructions_outlined, size: 18),
                          SizedBox(width: 10),
                          Text('Блок кода (```)'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'formula',
                      child: Row(
                        children: [
                          Icon(Icons.functions_rounded, size: 18),
                          SizedBox(width: 10),
                          Text('Формула (\$\$)'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'divider',
                      child: Row(
                        children: [
                          Icon(Icons.horizontal_rule_rounded, size: 18),
                          SizedBox(width: 10),
                          Text('Разделитель (---)'),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          // Капсула 3: Эмодзи
          Container(
            width: 44,
            height: 44,
            decoration: pillDecoration(isCircle: true),
            child: IconButton(
              tooltip: 'Вставить эмодзи',
              onPressed: () => _showEmojiPicker(context),
              icon: const Icon(Icons.sentiment_satisfied_alt_rounded, size: 21),
            ),
          ),
        ],
      ),
    );
  }
}

class _PillTextButton extends StatelessWidget {
  const _PillTextButton({
    required this.tooltip,
    required this.label,
    required this.style,
    required this.onPressed,
  });

  final String tooltip;
  final String label;
  final TextStyle style;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          child: Text(label, style: style),
        ),
      ),
    );
  }
}
