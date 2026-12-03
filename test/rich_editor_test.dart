import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sync_notes/config/app_config.dart';
import 'package:sync_notes/data/repositories/notes_repository.dart';
import 'package:sync_notes/main.dart';
import 'package:sync_notes/ui/features/notes/view_models/notes_view_model.dart';
import 'package:sync_notes/ui/features/notes/widgets/rich_note_controller.dart';

import 'notes_repository_sync_test.dart';

void main() {
  group('RichNoteEditingController', () {
    test('toggles inline bold, italic, underline, and unwraps cleanly', () {
      final ctrl = RichNoteEditingController(text: 'Привет мир');
      ctrl.selection = const TextSelection(baseOffset: 7, extentOffset: 10);

      ctrl.toggleWrap('**');
      expect(ctrl.text, 'Привет **мир**');
      expect(ctrl.selection, const TextSelection(baseOffset: 9, extentOffset: 12));

      // Повторный вызов снимает обёртку
      ctrl.toggleWrap('**');
      expect(ctrl.text, 'Привет мир');

      ctrl.selection = const TextSelection(baseOffset: 0, extentOffset: 6);
      ctrl.toggleWrap('__');
      expect(ctrl.text, '__Привет__ мир');

      ctrl.dispose();
    });

    test('toggles headings, checklists, tables, and links', () {
      final ctrl = RichNoteEditingController(text: 'Заголовок');
      ctrl.selection = const TextSelection.collapsed(offset: 4);

      ctrl.toggleLinePrefix('# ');
      expect(ctrl.text, '# Заголовок');

      ctrl.toggleLinePrefix('## ');
      expect(ctrl.text, '## Заголовок');

      ctrl.toggleLinePrefix('- [ ] ');
      expect(ctrl.text, '- [ ] Заголовок');

      ctrl.insertLink(label: 'Сайт', url: 'https://example.com');
      expect(ctrl.text, contains('[Сайт](https://example.com)'));

      ctrl.insertTable(columns: 2, rows: 1);
      expect(ctrl.text, contains('| Столбец 1 | Столбец 2 |'));

      ctrl.dispose();
    });

    testWidgets('preserves exact text length in buildTextSpan across all Rich syntax',
        (WidgetTester tester) async {
      const sample = '''
# Заголовок 1
## Заголовок 2
> Цитата с **жирным**, *курсивом*, __подчёркнутым__, ~~зачёркнутым~~
- [ ] Открытая задача и `код`
- [x] Выполненная задача и ||спойлер||
Ссылка: [Mikagami](https://github.com/TheAbduazimM/mikagami) и \$\$E=mc^2\$\$
---
```
final x = 42;
```''';

      final ctrl = RichNoteEditingController(text: sample);
      addTearDown(ctrl.dispose);

      late TextSpan builtSpan;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              builtSpan = ctrl.buildTextSpan(
                context: context,
                style: const TextStyle(fontSize: 16),
                withComposing: false,
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(builtSpan.toPlainText(), sample);
    });
  });

  testWidgets(
    'Ctrl+F enters fullscreen editor mode with full Telegram-style formatting bar and Esc exits',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final local = InMemoryLocalNotesStore();
      final repo = NotesRepository(
        localStore: local,
        authService: FakeAuthService(initialUser: null),
        connectivityMonitor: FakeConnectivityMonitor(initialOnline: false),
      );
      final vm = NotesViewModel(repository: repo);
      addTearDown(() async {
        vm.dispose();
        await repo.dispose();
      });
      await vm.init();

      await tester.pumpWidget(
        SyncNotesApp(
          initialConfig: const AppConfig(supabaseUrl: '', supabaseAnonKey: ''),
          initialSupabaseReady: false,
          overrideViewModel: vm,
          startInAuthScreen: false,
        ),
      );
      await tester.pump();

      // До Ctrl+F боковая панель папок видна
      expect(find.text('Новая папка'), findsOneWidget);

      // Нажимаем Ctrl+F -> включается полноэкранный редактор и раскрывается полное меню Rich Text
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Новая папка'), findsNothing);
      expect(find.text('Aa'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(find.byIcon(Icons.undo_rounded), findsOneWidget);
      expect(find.byIcon(Icons.table_chart_outlined), findsOneWidget);
      expect(find.byIcon(Icons.link_rounded), findsOneWidget);
      expect(find.byIcon(Icons.functions_rounded), findsOneWidget);
      expect(find.byIcon(Icons.sentiment_satisfied_alt_rounded), findsOneWidget);

      // Нажимаем Esc -> выходим из полноэкранного режима
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Новая папка'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
