import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../data/services/image_storage_service.dart';
import 'note_image_widgets.dart';

/// Режим чтения Rich Text с кликабельными ссылками, интерактивными чек-листами,
/// картинками, таблицами, блоками кода и скрытыми спойлерами.
class RichNotePreview extends StatefulWidget {
  const RichNotePreview({
    super.key,
    required this.title,
    required this.content,
    required this.onToggleCheckboxLine,
    this.imageStorage,
    this.userId,
  });

  final String title;
  final String content;
  final ValueChanged<int> onToggleCheckboxLine;
  final ImageStorageService? imageStorage;
  final String? userId;

  @override
  State<RichNotePreview> createState() => _RichNotePreviewState();
}

class _RichNotePreviewState extends State<RichNotePreview> {
  final Set<String> _revealedSpoilers = {};

  static final RegExp _inlinePattern = RegExp(
    r'(\*\*[^*\n]+?\*\*)' // 1: bold
    r'|(__[^_\n]+?__)' // 2: underline
    r'|(~~[^~\n]+?~~)' // 3: strikethrough
    r'|(\|\|[^|\n]+?\|\|)' // 4: spoiler
    r'|(`[^`\n]+?`)' // 5: inline code
    r'|(\$\$[^$\n]+?\$\$)' // 6: formula
    r'|(\[[^\]\n]+\]\([^)\n]+\))' // 7: link
    r'|(\*[^*\n]+?\*)', // 8: italic
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle = theme.textTheme.bodyLarge?.copyWith(height: 1.6) ??
        const TextStyle(fontSize: 16, height: 1.6);

    final lines = widget.content.split('\n');
    final widgets = <Widget>[];

    if (widget.title.trim().isNotEmpty) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: SelectableText(
            widget.title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
        ),
      );
    }

    var i = 0;
    while (i < lines.length) {
      final line = lines[i];

      // Блок кода ```
      if (line.trimLeft().startsWith('```')) {
        final codeLines = <String>[];
        i++;
        while (i < lines.length && !lines[i].trimLeft().startsWith('```')) {
          codeLines.add(lines[i]);
          i++;
        }
        i++;
        widgets.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(
              codeLines.join('\n'),
              style: baseStyle.copyWith(fontFamily: 'monospace', fontSize: 14),
            ),
          ),
        );
        continue;
      }

      // Таблица Markdown (| ... |)
      if (line.trim().startsWith('|') &&
          line.trim().endsWith('|') &&
          i + 1 < lines.length &&
          lines[i + 1].contains('---')) {
        final tableRows = <List<String>>[];
        final headerCells = _splitTableRow(line);
        tableRows.add(headerCells);
        i += 2; // пропускаем строку-разделитель
        while (i < lines.length &&
            lines[i].trim().startsWith('|') &&
            lines[i].trim().endsWith('|')) {
          tableRows.add(_splitTableRow(lines[i]));
          i++;
        }
        widgets.add(_buildTableWidget(context, tableRows));
        continue;
      }

      // Встроенное изображение ![alt](mikagami-img://...) или ![alt](https://...)
      final imgMatch =
          RegExp(r'^!\[([^\]]*)\]\(([^)\s]+)\)$').firstMatch(line.trim());
      if (imgMatch != null) {
        final rawSrc = imgMatch.group(2)!;
        if (rawSrc.startsWith(ImageStorageService.schemePrefix) &&
            widget.imageStorage != null) {
          final fileName =
              rawSrc.substring(ImageStorageService.schemePrefix.length);
          widgets.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: NoteImageTile(
                  fileName: fileName,
                  imageStorage: widget.imageStorage!,
                  userId: widget.userId,
                  fit: BoxFit.contain,
                  borderRadius: 14,
                ),
              ),
            ),
          );
          i++;
          continue;
        } else if (rawSrc.startsWith('http://') ||
            rawSrc.startsWith('https://')) {
          widgets.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.network(
                  rawSrc,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          );
          i++;
          continue;
        }
      }

      // Разделитель ---
      if (line.trim() == '---' || line.trim() == '***') {
        widgets.add(const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Divider(),
        ));
        i++;
        continue;
      }

      // Интерактивный чек-лист (- [ ] / - [x])
      final checkMatch = RegExp(r'^- \[([ xX])\] (.*)$').firstMatch(line);
      if (checkMatch != null) {
        final lineIndex = i;
        final isDone = checkMatch.group(1)!.toLowerCase() == 'x';
        final textPart = checkMatch.group(2)!;
        widgets.add(
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => widget.onToggleCheckboxLine(lineIndex),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2, right: 10),
                    child: Icon(
                      isDone
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      size: 20,
                      color: isDone
                          ? Colors.green.shade600
                          : theme.colorScheme.primary,
                    ),
                  ),
                  Expanded(
                    child: Text.rich(
                      _buildInlineSpan(
                        context,
                        textPart,
                        isDone
                            ? baseStyle.copyWith(
                                decoration: TextDecoration.lineThrough,
                                color: theme.colorScheme.onSurfaceVariant,
                              )
                            : baseStyle,
                        lineIndex,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        i++;
        continue;
      }

      // Заголовки
      final headingMatch = RegExp(r'^(#{1,3}) (.*)$').firstMatch(line);
      if (headingMatch != null) {
        final level = headingMatch.group(1)!.length;
        final headingText = headingMatch.group(2)!;
        final size = switch (level) {
          1 => 24.0,
          2 => 20.0,
          _ => 17.5,
        };
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: SelectableText.rich(
              _buildInlineSpan(
                context,
                headingText,
                baseStyle.copyWith(fontSize: size, fontWeight: FontWeight.w700),
                i,
              ),
            ),
          ),
        );
        i++;
        continue;
      }

      // Цитата >
      if (line.startsWith('> ')) {
        widgets.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: theme.colorScheme.primary, width: 3),
              ),
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.22),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(8),
                bottomRight: Radius.circular(8),
              ),
            ),
            child: SelectableText.rich(
              _buildInlineSpan(
                context,
                line.substring(2),
                baseStyle.copyWith(
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                i,
              ),
            ),
          ),
        );
        i++;
        continue;
      }

      // Маркированный список
      if (line.startsWith('- ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 6, top: 2, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: baseStyle.copyWith(fontWeight: FontWeight.w700)),
                Expanded(
                  child: SelectableText.rich(
                    _buildInlineSpan(context, line.substring(2), baseStyle, i),
                  ),
                ),
              ],
            ),
          ),
        );
        i++;
        continue;
      }

      // Обычный абзац / пустая строка
      if (line.trim().isEmpty) {
        widgets.add(const SizedBox(height: 10));
      } else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: SelectableText.rich(
              _buildInlineSpan(context, line, baseStyle, i),
            ),
          ),
        );
      }
      i++;
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
      children: widgets,
    );
  }

  List<String> _splitTableRow(String line) {
    final trimmed = line.trim();
    final inner = trimmed.substring(1, trimmed.length - 1);
    return inner.split('|').map((c) => c.trim()).toList();
  }

  Widget _buildTableWidget(BuildContext context, List<List<String>> rows) {
    final theme = Theme.of(context);
    final colCount = rows.fold<int>(
      0,
      (maxLen, row) => row.length > maxLen ? row.length : maxLen,
    );
    if (colCount == 0) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(8),
          ),
          children: [
            for (var r = 0; r < rows.length; r++)
              TableRow(
                decoration: r == 0
                    ? BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.55),
                      )
                    : null,
                children: [
                  for (var c = 0; c < colCount; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Text(
                        c < rows[r].length ? rows[r][c] : '',
                        style: r == 0
                            ? const TextStyle(fontWeight: FontWeight.w700)
                            : null,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  TextSpan _buildInlineSpan(
    BuildContext context,
    String text,
    TextStyle baseStyle,
    int lineIndex,
  ) {
    final theme = Theme.of(context);
    final children = <InlineSpan>[];
    var cursor = 0;
    var spoilerIdx = 0;

    for (final match in _inlinePattern.allMatches(text)) {
      if (match.start > cursor) {
        children.add(
          TextSpan(text: text.substring(cursor, match.start), style: baseStyle),
        );
      }

      final token = match.group(0)!;
      if (match.group(1) != null) {
        children.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: baseStyle.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (match.group(2) != null) {
        children.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: baseStyle.copyWith(decoration: TextDecoration.underline),
          ),
        );
      } else if (match.group(3) != null) {
        children.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: baseStyle.copyWith(decoration: TextDecoration.lineThrough),
          ),
        );
      } else if (match.group(4) != null) {
        final key = '$lineIndex:${spoilerIdx++}';
        final inner = token.substring(2, token.length - 2);
        final revealed = _revealedSpoilers.contains(key);
        children.add(
          TextSpan(
            text: inner,
            style: baseStyle.copyWith(
              color: revealed ? baseStyle.color : Colors.transparent,
              backgroundColor: theme.colorScheme.secondaryContainer,
            ),
            recognizer: TapGestureRecognizer()
              ..onTap = () {
                setState(() {
                  if (revealed) {
                    _revealedSpoilers.remove(key);
                  } else {
                    _revealedSpoilers.add(key);
                  }
                });
              },
          ),
        );
      } else if (match.group(5) != null) {
        children.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: baseStyle.copyWith(
              fontFamily: 'monospace',
              fontSize: (baseStyle.fontSize ?? 16) - 1,
              backgroundColor:
                  theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
            ),
          ),
        );
      } else if (match.group(6) != null) {
        children.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: baseStyle.copyWith(
              fontFamily: 'monospace',
              color: theme.colorScheme.tertiary,
              backgroundColor:
                  theme.colorScheme.tertiaryContainer.withValues(alpha: 0.45),
            ),
          ),
        );
      } else if (match.group(7) != null) {
        final sep = token.indexOf('](');
        final label = token.substring(1, sep);
        final url = token.substring(sep + 2, token.length - 1);
        children.add(
          TextSpan(
            text: label,
            style: baseStyle.copyWith(
              color: theme.colorScheme.primary,
              decoration: TextDecoration.underline,
              decorationColor: theme.colorScheme.primary,
            ),
            recognizer: TapGestureRecognizer()
              ..onTap = () {
                final uri = Uri.tryParse(url);
                if (uri != null) {
                  unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
                }
              },
          ),
        );
      } else if (match.group(8) != null) {
        children.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: baseStyle.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      }

      cursor = match.end;
    }

    if (cursor < text.length) {
      children.add(TextSpan(text: text.substring(cursor), style: baseStyle));
    }

    return TextSpan(style: baseStyle, children: children);
  }
}
