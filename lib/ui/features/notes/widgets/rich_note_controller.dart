import 'package:material_ui/material_ui.dart';

/// Контроллер редактора с живым отображением Rich Text (в стиле Telegram / Markdown Live Preview).
///
/// Гарантирует 100% совпадение длины символов в `buildTextSpan` с `text`,
/// поэтому курсор, выделение и Undo/Redo работают без смещений.
class RichNoteEditingController extends TextEditingController {
  RichNoteEditingController({super.text});

  static final RegExp _inlinePattern = RegExp(
    r'(\*\*[^*\n]+?\*\*)' // 1: bold
    r'|(__[^_\n]+?__)' // 2: underline
    r'|(~~[^~\n]+?~~)' // 3: strikethrough
    r'|(\|\|[^|\n]+?\|\|)' // 4: spoiler
    r'|(`[^`\n]+?`)' // 5: inline code
    r'|(\$\$[^$\n]+?\$\$)' // 6: inline formula
    r'|(\[[^\]\n]+\]\([^)\n]+\))' // 7: link
    r'|(\*[^*\n]+?\*)', // 8: italic
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final baseStyle = style ?? const TextStyle();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final syntaxStyle = baseStyle.copyWith(
      color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.42),
      fontWeight: FontWeight.normal,
      fontStyle: FontStyle.normal,
      decoration: TextDecoration.none,
    );

    final fullText = value.text;
    if (fullText.isEmpty) {
      return TextSpan(style: baseStyle, text: '');
    }

    final children = <InlineSpan>[];
    final lines = fullText.split('\n');
    var inCodeBlock = false;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final isFence = line.trimLeft().startsWith('```');

      if (isFence) {
        inCodeBlock = !inCodeBlock;
        children.add(
          TextSpan(
            text: line,
            style: baseStyle.copyWith(
              fontFamily: 'monospace',
              color: theme.colorScheme.primary.withValues(alpha: 0.65),
              backgroundColor: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: isDark ? 0.35 : 0.5),
            ),
          ),
        );
      } else if (inCodeBlock) {
        children.add(
          TextSpan(
            text: line,
            style: baseStyle.copyWith(
              fontFamily: 'monospace',
              fontSize: (baseStyle.fontSize ?? 16) - 1,
              backgroundColor: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: isDark ? 0.35 : 0.5),
            ),
          ),
        );
      } else {
        _appendFormattedLine(
          children: children,
          line: line,
          baseStyle: baseStyle,
          syntaxStyle: syntaxStyle,
          theme: theme,
          isDark: isDark,
        );
      }

      if (i < lines.length - 1) {
        children.add(const TextSpan(text: '\n'));
      }
    }

    return TextSpan(style: baseStyle, children: children);
  }

  void _appendFormattedLine({
    required List<InlineSpan> children,
    required String line,
    required TextStyle baseStyle,
    required TextStyle syntaxStyle,
    required ThemeData theme,
    required bool isDark,
  }) {
    final headingMatch = RegExp(r'^(#{1,3} )(.*)$').firstMatch(line);
    if (headingMatch != null) {
      final prefix = headingMatch.group(1)!;
      final rest = headingMatch.group(2)!;
      final level = prefix.trim().length;
      final fontSize = switch (level) {
        1 => (baseStyle.fontSize ?? 16) + 8,
        2 => (baseStyle.fontSize ?? 16) + 5,
        _ => (baseStyle.fontSize ?? 16) + 2.5,
      };
      final headingStyle = baseStyle.copyWith(
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        height: 1.35,
      );
      children.add(TextSpan(text: prefix, style: syntaxStyle.copyWith(fontSize: fontSize)));
      _appendInlineSpans(
        children: children,
        text: rest,
        baseStyle: headingStyle,
        syntaxStyle: syntaxStyle.copyWith(fontSize: fontSize),
        theme: theme,
        isDark: isDark,
      );
      return;
    }

    final quoteMatch = RegExp(r'^(> )(.*)$').firstMatch(line);
    if (quoteMatch != null) {
      final prefix = quoteMatch.group(1)!;
      final rest = quoteMatch.group(2)!;
      final quoteStyle = baseStyle.copyWith(
        fontStyle: FontStyle.italic,
        color: theme.colorScheme.onSurfaceVariant,
      );
      children.add(
        TextSpan(
          text: prefix,
          style: baseStyle.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      _appendInlineSpans(
        children: children,
        text: rest,
        baseStyle: quoteStyle,
        syntaxStyle: syntaxStyle,
        theme: theme,
        isDark: isDark,
      );
      return;
    }

    final checkedMatch = RegExp(r'^(- \[[xX]\] )(.*)$').firstMatch(line);
    if (checkedMatch != null) {
      final prefix = checkedMatch.group(1)!;
      final rest = checkedMatch.group(2)!;
      children.add(
        TextSpan(
          text: prefix,
          style: baseStyle.copyWith(
            fontFamily: 'monospace',
            color: Colors.green.shade600,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      children.add(
        TextSpan(
          text: rest,
          style: baseStyle.copyWith(
            decoration: TextDecoration.lineThrough,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
          ),
        ),
      );
      return;
    }

    final uncheckedMatch = RegExp(r'^(- \[ \] )(.*)$').firstMatch(line);
    if (uncheckedMatch != null) {
      final prefix = uncheckedMatch.group(1)!;
      final rest = uncheckedMatch.group(2)!;
      children.add(
        TextSpan(
          text: prefix,
          style: baseStyle.copyWith(
            fontFamily: 'monospace',
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      _appendInlineSpans(
        children: children,
        text: rest,
        baseStyle: baseStyle,
        syntaxStyle: syntaxStyle,
        theme: theme,
        isDark: isDark,
      );
      return;
    }

    if (line.trim() == '---' || line.trim() == '***') {
      children.add(
        TextSpan(
          text: line,
          style: baseStyle.copyWith(
            color: theme.colorScheme.outline,
            letterSpacing: 3,
          ),
        ),
      );
      return;
    }

    _appendInlineSpans(
      children: children,
      text: line,
      baseStyle: baseStyle,
      syntaxStyle: syntaxStyle,
      theme: theme,
      isDark: isDark,
    );
  }

  void _appendInlineSpans({
    required List<InlineSpan> children,
    required String text,
    required TextStyle baseStyle,
    required TextStyle syntaxStyle,
    required ThemeData theme,
    required bool isDark,
  }) {
    var cursor = 0;

    for (final match in _inlinePattern.allMatches(text)) {
      if (match.start > cursor) {
        children.add(
          TextSpan(text: text.substring(cursor, match.start), style: baseStyle),
        );
      }

      final token = match.group(0)!;
      if (match.group(1) != null) {
        // **bold**
        _addWrapped(
          children,
          token,
          2,
          2,
          syntaxStyle,
          baseStyle.copyWith(fontWeight: FontWeight.w700),
        );
      } else if (match.group(2) != null) {
        // __underline__
        _addWrapped(
          children,
          token,
          2,
          2,
          syntaxStyle,
          baseStyle.copyWith(decoration: TextDecoration.underline),
        );
      } else if (match.group(3) != null) {
        // ~~strikethrough~~
        _addWrapped(
          children,
          token,
          2,
          2,
          syntaxStyle,
          baseStyle.copyWith(decoration: TextDecoration.lineThrough),
        );
      } else if (match.group(4) != null) {
        // ||spoiler||
        _addWrapped(
          children,
          token,
          2,
          2,
          syntaxStyle,
          baseStyle.copyWith(
            backgroundColor: theme.colorScheme.secondaryContainer
                .withValues(alpha: isDark ? 0.55 : 0.75),
          ),
        );
      } else if (match.group(5) != null) {
        // `code`
        _addWrapped(
          children,
          token,
          1,
          1,
          syntaxStyle,
          baseStyle.copyWith(
            fontFamily: 'monospace',
            fontSize: (baseStyle.fontSize ?? 16) - 1,
            backgroundColor: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: isDark ? 0.55 : 0.75),
          ),
        );
      } else if (match.group(6) != null) {
        // $$formula$$
        _addWrapped(
          children,
          token,
          2,
          2,
          syntaxStyle,
          baseStyle.copyWith(
            fontFamily: 'monospace',
            color: theme.colorScheme.tertiary,
            backgroundColor: theme.colorScheme.tertiaryContainer
                .withValues(alpha: isDark ? 0.35 : 0.45),
          ),
        );
      } else if (match.group(7) != null) {
        // [label](url)
        final closeBracket = token.indexOf('](');
        final label = token.substring(1, closeBracket);
        final rest = token.substring(closeBracket);
        children
          ..add(TextSpan(text: '[', style: syntaxStyle))
          ..add(
            TextSpan(
              text: label,
              style: baseStyle.copyWith(
                color: theme.colorScheme.primary,
                decoration: TextDecoration.underline,
                decorationColor: theme.colorScheme.primary,
              ),
            ),
          )
          ..add(TextSpan(text: rest, style: syntaxStyle));
      } else if (match.group(8) != null) {
        // *italic*
        _addWrapped(
          children,
          token,
          1,
          1,
          syntaxStyle,
          baseStyle.copyWith(fontStyle: FontStyle.italic),
        );
      }

      cursor = match.end;
    }

    if (cursor < text.length) {
      children.add(TextSpan(text: text.substring(cursor), style: baseStyle));
    }
  }

  void _addWrapped(
    List<InlineSpan> children,
    String token,
    int prefixLen,
    int suffixLen,
    TextStyle markerStyle,
    TextStyle innerStyle,
  ) {
    children
      ..add(TextSpan(text: token.substring(0, prefixLen), style: markerStyle))
      ..add(
        TextSpan(
          text: token.substring(prefixLen, token.length - suffixLen),
          style: innerStyle,
        ),
      )
      ..add(
        TextSpan(
          text: token.substring(token.length - suffixLen),
          style: markerStyle,
        ),
      );
  }

  // -------------------- Команды форматирования --------------------

  /// Оборачивает выделенный текст в маркеры (например `**` для жирного) или снимает их.
  void toggleWrap(String prefix, [String? suffix]) {
    final endMarker = suffix ?? prefix;
    final currentText = text;
    var sel = selection;

    if (!sel.isValid) {
      sel = TextSelection.collapsed(offset: currentText.length);
    }

    final start = sel.start;
    final end = sel.end;
    final selected = currentText.substring(start, end);

    // Если выделение уже обёрнуто снаружи — снимаем обёртку
    final hasOutside = start >= prefix.length &&
        end + endMarker.length <= currentText.length &&
        currentText.substring(start - prefix.length, start) == prefix &&
        currentText.substring(end, end + endMarker.length) == endMarker;

    if (hasOutside) {
      final newText = currentText.replaceRange(
        start - prefix.length,
        end + endMarker.length,
        selected,
      );
      value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: start - prefix.length,
          extentOffset: end - prefix.length,
        ),
      );
      return;
    }

    // Если выделение содержит маркеры внутри — снимаем их
    if (selected.length >= prefix.length + endMarker.length &&
        selected.startsWith(prefix) &&
        selected.endsWith(endMarker)) {
      final inner = selected.substring(
        prefix.length,
        selected.length - endMarker.length,
      );
      final newText = currentText.replaceRange(start, end, inner);
      value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: start,
          extentOffset: start + inner.length,
        ),
      );
      return;
    }

    final wrapped = '$prefix$selected$endMarker';
    final newText = currentText.replaceRange(start, end, wrapped);
    final newStart = start + prefix.length;
    final newEnd = newStart + selected.length;
    value = TextEditingValue(
      text: newText,
      selection: TextSelection(baseOffset: newStart, extentOffset: newEnd),
    );
  }

  /// Переключает строчный префикс (`# `, `## `, `### `, `> `, `- `, `1. `, `- [ ] `) для текущих строк.
  void toggleLinePrefix(String prefix) {
    final currentText = text;
    var sel = selection;
    if (!sel.isValid) {
      sel = TextSelection.collapsed(offset: currentText.length);
    }

    final lineStart = currentText.lastIndexOf('\n', sel.start > 0 ? sel.start - 1 : 0);
    final blockStart = lineStart == -1 ? 0 : lineStart + 1;
    final nextNewline = currentText.indexOf('\n', sel.end);
    final blockEnd = nextNewline == -1 ? currentText.length : nextNewline;

    final block = currentText.substring(blockStart, blockEnd);
    final lines = block.split('\n');
    final headingOrBlockRegex = RegExp(r'^(#{1,3} |> |- \[[ xX]\] |- |\d+\. )');

    final updatedLines = <String>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (prefix.isEmpty) {
        updatedLines.add(line.replaceFirst(headingOrBlockRegex, ''));
      } else if (prefix == '1. ') {
        final numbered = '${i + 1}. ';
        if (RegExp(r'^\d+\. ').hasMatch(line)) {
          updatedLines.add(line.replaceFirst(RegExp(r'^\d+\. '), ''));
        } else {
          updatedLines.add('$numbered${line.replaceFirst(headingOrBlockRegex, '')}');
        }
      } else if (line.startsWith(prefix)) {
        updatedLines.add(line.substring(prefix.length));
      } else {
        updatedLines.add('$prefix${line.replaceFirst(headingOrBlockRegex, '')}');
      }
    }

    final replacement = updatedLines.join('\n');
    final newText = currentText.replaceRange(blockStart, blockEnd, replacement);
    value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: blockStart + replacement.length),
    );
  }

  void insertLink({required String label, required String url}) {
    final cleanLabel = label.trim().isEmpty ? url.trim() : label.trim();
    final cleanUrl = url.trim();
    insertText('[$cleanLabel]($cleanUrl)');
  }

  void insertTable({int columns = 3, int rows = 2}) {
    final header = '| ${List.generate(columns, (i) => 'Столбец ${i + 1}').join(' | ')} |';
    final separator = '| ${List.generate(columns, (_) => '---').join(' | ')} |';
    final body = List.generate(
      rows,
      (_) => '| ${List.generate(columns, (_) => 'Текст').join(' | ')} |',
    ).join('\n');

    final prefix = text.isEmpty || text.endsWith('\n') ? '' : '\n\n';
    insertText('$prefix$header\n$separator\n$body\n');
  }

  void insertCodeBlock() {
    final prefix = text.isEmpty || text.endsWith('\n') ? '' : '\n';
    const block = '```\n\n```\n';
    final currentText = text;
    final sel = selection.isValid
        ? selection
        : TextSelection.collapsed(offset: currentText.length);
    final insertPos = sel.start;
    final selected = currentText.substring(sel.start, sel.end);

    if (selected.isNotEmpty) {
      final wrapped = '$prefix```\n$selected\n```\n';
      final newText = currentText.replaceRange(sel.start, sel.end, wrapped);
      value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: insertPos + wrapped.length),
      );
      return;
    }

    final fullInsert = '$prefix$block';
    final newText = currentText.replaceRange(sel.start, sel.end, fullInsert);
    value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: insertPos + prefix.length + 4),
    );
  }

  void insertDivider() {
    final prefix = text.isEmpty || text.endsWith('\n') ? '' : '\n';
    insertText('$prefix---\n');
  }

  void insertText(String snippet) {
    final currentText = text;
    final sel = selection.isValid
        ? selection
        : TextSelection.collapsed(offset: currentText.length);
    final newText = currentText.replaceRange(sel.start, sel.end, snippet);
    value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: sel.start + snippet.length),
    );
  }
}
