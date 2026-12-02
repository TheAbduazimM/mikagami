import 'package:flutter_test/flutter_test.dart';
import 'package:sync_notes/data/repositories/notes_repository.dart';
import 'package:sync_notes/ui/features/notes/view_models/notes_view_model.dart';

import 'notes_repository_sync_test.dart';

void main() {
  group('NotesViewModel multi-file & folders', () {
    test('manages folders, multiple files, duplicates, moves, and search',
        () async {
      final local = InMemoryLocalNotesStore();
      final auth = FakeAuthService(initialUser: null);
      final connectivity = FakeConnectivityMonitor(initialOnline: false);

      var tick = DateTime.utc(2026, 12, 2, 14, 0, 0);
      DateTime nextTime() {
        tick = tick.add(const Duration(seconds: 5));
        return tick;
      }

      final repo = NotesRepository(
        localStore: local,
        authService: auth,
        connectivityMonitor: connectivity,
        clock: nextTime,
      );
      final vm = NotesViewModel(repository: repo);
      await vm.init();

      // Создаём две папки
      final workFolder = await vm.createFolder(name: 'Работа');
      final ideasFolder = await vm.createFolder(name: 'Идеи');
      expect(vm.folders.length, 2);

      // Создаём файл в текущей активной папке («Идеи»)
      final ideaFile = await vm.createNote(
        title: 'Идея 1',
        content: 'Синхронизация заметок',
      );
      expect(ideaFile.folderId, ideasFolder.id);
      expect(vm.noteCountForFolder(ideasFolder.id), 1);

      // Дублируем файл
      final duplicated = await vm.duplicateNote(ideaFile);
      expect(duplicated.title, 'Идея 1 (копия)');
      expect(vm.noteCountForFolder(ideasFolder.id), 2);

      // Перемещаем копию в папку «Работа»
      await vm.moveNoteToFolder(duplicated, workFolder.id);
      expect(vm.noteCountForFolder(workFolder.id), 1);
      expect(vm.noteCountForFolder(ideasFolder.id), 1);

      // Удаляем папку «Работа» — файл не пропадает, а переходит в «Без папки»
      await vm.deleteFolder(workFolder);
      expect(vm.folders.length, 1);
      expect(vm.totalNotesCount, 2);
      expect(vm.unfiledNotesCount, 1);

      // Поиск по всем файлам
      await vm.selectFolder(const FolderSelection.all());
      await vm.setSearchQuery('копия');
      expect(vm.notes.length, 1);

      vm.dispose();
      await repo.dispose();
    });
  });
}
