import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    this.displayName = '',
  });

  final String id;
  final String email;
  final String displayName;

  String get effectiveName {
    final trimmed = displayName.trim();
    if (trimmed.isNotEmpty) return trimmed;
    final atIndex = email.indexOf('@');
    if (atIndex > 0) return email.substring(0, atIndex);
    return 'Пользователь';
  }

  String get initials {
    final parts = effectiveName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  AppUser copyWith({String? id, String? email, String? displayName}) {
    return AppUser(
      id: id ?? this.id,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
    );
  }
}

abstract class AuthService {
  bool get isConfigured;
  AppUser? get currentUser;
  Stream<AppUser?> get authStateChanges;

  Future<AppUser> signIn({required String email, required String password});
  Future<AppUser?> signUp({
    required String email,
    required String password,
    String? displayName,
  });
  Future<AppUser> updateDisplayName(String displayName);
  Future<void> updatePassword(String newPassword);
  Future<void> signOut();
}

/// Заглушка, когда Supabase ещё не настроен — приложение работает локально офлайн.
class LocalOnlyAuthService implements AuthService {
  @override
  bool get isConfigured => false;

  @override
  AppUser? get currentUser => null;

  @override
  Stream<AppUser?> get authStateChanges => const Stream<AppUser?>.empty();

  @override
  Future<AppUser> signIn({required String email, required String password}) {
    throw StateError('Supabase не настроен.');
  }

  @override
  Future<AppUser?> signUp({
    required String email,
    required String password,
    String? displayName,
  }) {
    throw StateError('Supabase не настроен.');
  }

  @override
  Future<AppUser> updateDisplayName(String displayName) {
    throw StateError('Supabase не настроен.');
  }

  @override
  Future<void> updatePassword(String newPassword) {
    throw StateError('Supabase не настроен.');
  }

  @override
  Future<void> signOut() async {}
}

class SupabaseAuthService implements AuthService {
  SupabaseAuthService(this._client);

  final SupabaseClient _client;

  @override
  bool get isConfigured => true;

  @override
  AppUser? get currentUser => _mapUser(_client.auth.currentUser);

  @override
  Stream<AppUser?> get authStateChanges =>
      _client.auth.onAuthStateChange.map((event) => _mapUser(event.session?.user));

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final response = await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    final user = _mapUser(response.user);
    if (user == null) {
      throw const AuthException('Не удалось получить данные пользователя.');
    }
    unawaited(_syncProfileRow(user));
    return user;
  }

  @override
  Future<AppUser?> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final cleanName = displayName?.trim() ?? '';
    final response = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: cleanName.isNotEmpty ? {'display_name': cleanName} : null,
    );
    if (response.session == null) {
      return null;
    }
    final user = _mapUser(response.user);
    if (user != null) {
      unawaited(_syncProfileRow(user));
    }
    return user;
  }

  @override
  Future<AppUser> updateDisplayName(String displayName) async {
    final cleanName = displayName.trim();
    final response = await _client.auth.updateUser(
      UserAttributes(data: {'display_name': cleanName}),
    );
    final user = _mapUser(response.user);
    if (user == null) {
      throw const AuthException('Пользователь не авторизован.');
    }
    await _syncProfileRow(user);
    return user;
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    await _client.auth.updateUser(UserAttributes(password: newPassword));
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  Future<void> _syncProfileRow(AppUser user) async {
    try {
      await _client.from('profiles').upsert({
        'id': user.id,
        'email': user.email,
        'display_name': user.displayName,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'id');
    } catch (_) {
      // Таблица profiles может ещё не существовать до применения миграции — не блокируем вход
    }
  }

  AppUser? _mapUser(User? user) {
    if (user == null) return null;
    final meta = user.userMetadata;
    final displayName = (meta?['display_name'] as String?) ?? '';
    return AppUser(
      id: user.id,
      email: user.email ?? '',
      displayName: displayName,
    );
  }
}
