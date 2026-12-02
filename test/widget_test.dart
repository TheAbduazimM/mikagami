import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sync_notes/config/app_config.dart';
import 'package:sync_notes/data/repositories/notes_repository.dart';
import 'package:sync_notes/main.dart';
import 'package:sync_notes/ui/features/notes/view_models/notes_view_model.dart';

import 'notes_repository_sync_test.dart';

void main() {
  testWidgets(
    'Mikagami renders 3-pane desktop layout with icon-only New File & Sync FABs',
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

      expect(find.text('Все файлы'), findsWidgets);
      expect(find.text('Новая папка'), findsOneWidget);
      expect(find.text('Новый файл'), findsNothing);
      expect(find.byIcon(Icons.note_add_outlined), findsOneWidget);
      expect(find.byIcon(Icons.sync_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.note_add_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Название файла'), findsOneWidget);
      expect(vm.notes.length, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets(
    'Mikagami renders compact Android layout with icon-only New File & Sync FABs and hides Supabase config',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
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

      expect(find.text('Новый файл'), findsNothing);
      expect(find.byIcon(Icons.note_add_outlined), findsOneWidget);
      expect(find.byIcon(Icons.sync_rounded), findsOneWidget);

      // Открываем окно аккаунта и убеждаемся, что Supabase URL/Key не отображаются
      await tester.tap(find.byIcon(Icons.account_circle_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.textContaining('Supabase'), findsNothing);
      expect(find.text('Аккаунт'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(find.byIcon(Icons.note_add_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Название файла'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets(
    'AuthScreen displays Mikagami branding without Supabase settings',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final local = InMemoryLocalNotesStore();
      final repo = NotesRepository(
        localStore: local,
        authService: FakeAuthService(initialUser: null),
        connectivityMonitor: FakeConnectivityMonitor(initialOnline: true),
      );
      final vm = NotesViewModel(repository: repo);
      addTearDown(() async {
        vm.dispose();
        await repo.dispose();
      });

      await vm.init();

      await tester.pumpWidget(
        SyncNotesApp(
          initialConfig: const AppConfig(
            supabaseUrl: 'https://demo.supabase.co',
            supabaseAnonKey: 'demo-key',
          ),
          initialSupabaseReady: true,
          overrideViewModel: vm,
          startInAuthScreen: true,
        ),
      );
      await tester.pump();

      expect(find.text('Mikagami'), findsOneWidget);
      expect(find.text('Войти в аккаунт'), findsOneWidget);
      expect(find.textContaining('Supabase'), findsNothing);

      await tester.tap(find.text('Продолжить локально без аккаунта'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byIcon(Icons.note_add_outlined), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
