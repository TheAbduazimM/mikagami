import 'package:shared_preferences/shared_preferences.dart';

/// Конфигурация подключения к облачному бэкенду (Supabase).
///
/// Для включения облачной синхронизации передайте параметры своего проекта при сборке:
/// `--dart-define=SUPABASE_URL=https://your-project.supabase.co`
/// `--dart-define=SUPABASE_ANON_KEY=your-publishable-or-anon-key`
///
/// Без этих параметров приложение работает в 100% локальном офлайн-режиме (SQLite).
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
  });

  static const String _envUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _envAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static const String _prefUrlKey = 'sync_notes_supabase_url';
  static const String _prefAnonKey = 'sync_notes_supabase_anon_key';

  final String supabaseUrl;
  final String supabaseAnonKey;

  bool get isSupabaseConfigured =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  static Future<AppConfig> load() async {
    if (_envUrl.isNotEmpty && _envAnonKey.isNotEmpty) {
      return const AppConfig(
        supabaseUrl: _envUrl,
        supabaseAnonKey: _envAnonKey,
      );
    }

    final prefs = await SharedPreferences.getInstance();
    return AppConfig(
      supabaseUrl: prefs.getString(_prefUrlKey) ?? '',
      supabaseAnonKey: prefs.getString(_prefAnonKey) ?? '',
    );
  }

  static Future<void> saveCustomCredentials({
    required String url,
    required String anonKey,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefUrlKey, url.trim());
    await prefs.setString(_prefAnonKey, anonKey.trim());
  }

  static Future<void> clearCustomCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefUrlKey);
    await prefs.remove(_prefAnonKey);
  }

  static bool get hasCompileTimeConfig =>
      _envUrl.isNotEmpty && _envAnonKey.isNotEmpty;
}
