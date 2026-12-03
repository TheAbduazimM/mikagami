import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/app_config.dart';
import 'data/repositories/notes_repository.dart';
import 'data/services/auth_service.dart';
import 'data/services/image_storage_service.dart';
import 'data/services/local_notes_store.dart';
import 'data/services/remote_notes_service.dart';
import 'data/services/window_fullscreen_service.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/auth/views/auth_screen.dart';
import 'ui/features/notes/view_models/notes_view_model.dart';
import 'ui/features/notes/views/notes_home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  WindowFullscreenService.ensureInitialized();
  SqliteLocalNotesStore.ensureInitializedForDesktop();

  final config = await AppConfig.load();
  var supabaseReady = false;

  if (config.isSupabaseConfigured) {
    try {
      await Supabase.initialize(
        url: config.supabaseUrl,
        publishableKey: config.supabaseAnonKey,
      );
      supabaseReady = true;
    } catch (_) {
      supabaseReady = false;
    }
  }

  runApp(
    SyncNotesApp(
      initialConfig: config,
      initialSupabaseReady: supabaseReady,
    ),
  );
}

class SyncNotesApp extends StatefulWidget {
  const SyncNotesApp({
    super.key,
    required this.initialConfig,
    required this.initialSupabaseReady,
    this.overrideViewModel,
    this.startInAuthScreen,
  });

  final AppConfig initialConfig;
  final bool initialSupabaseReady;
  final NotesViewModel? overrideViewModel;
  final bool? startInAuthScreen;

  @override
  State<SyncNotesApp> createState() => _SyncNotesAppState();
}

class _SyncNotesAppState extends State<SyncNotesApp> {
  late bool _supabaseReady;
  NotesRepository? _repository;
  late NotesViewModel _viewModel;
  bool _ownsViewModel = false;
  late bool _showAuthScreen;

  @override
  void initState() {
    super.initState();
    _supabaseReady = widget.initialSupabaseReady;

    if (widget.overrideViewModel != null) {
      _viewModel = widget.overrideViewModel!;
      _ownsViewModel = false;
    } else {
      _ownsViewModel = true;
      _buildDependencies();
      unawaited(_viewModel.init());
    }

    _showAuthScreen = widget.startInAuthScreen ??
        (_supabaseReady && _viewModel.currentUser == null);
  }

  void _buildDependencies() {
    final localStore = SqliteLocalNotesStore();
    final AuthService authService;
    final RemoteNotesService? remoteService;
    final ImageStorageService imageStorage;

    if (_supabaseReady) {
      final client = Supabase.instance.client;
      authService = SupabaseAuthService(client);
      remoteService = SupabaseNotesService(client);
      imageStorage = ImageStorageService(supabaseClient: client);
    } else {
      authService = LocalOnlyAuthService();
      remoteService = null;
      imageStorage = ImageStorageService();
    }

    _repository = NotesRepository(
      localStore: localStore,
      authService: authService,
      remoteService: remoteService,
      imageStorage: imageStorage,
    );
    _viewModel = NotesViewModel(repository: _repository!);
  }

  @override
  void dispose() {
    if (_ownsViewModel) {
      _viewModel.dispose();
      unawaited(_repository?.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        return MaterialApp(
          title: 'Mikagami',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: _viewModel.themeMode,
          home: _showAuthScreen
              ? AuthScreen(
                  viewModel: _viewModel,
                  onContinueLocally: () =>
                      setState(() => _showAuthScreen = false),
                  onAuthenticated: () =>
                      setState(() => _showAuthScreen = false),
                )
              : NotesHomeScreen(
                  viewModel: _viewModel,
                  enableAutoUpdateCheck: widget.overrideViewModel == null,
                  onOpenAuthScreen: () =>
                      setState(() => _showAuthScreen = true),
                ),
        );
      },
    );
  }
}
