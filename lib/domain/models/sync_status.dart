enum SyncState {
  /// Облако не настроено или пользователь не вошёл в аккаунт — заметки хранятся локально.
  localOnly,

  /// Нет подключения к интернету — изменения копятся локально и отправятся при появлении сети.
  offline,

  /// Идёт обмен данными с Supabase.
  syncing,

  /// Все локальные изменения успешно синхронизированы.
  synced,

  /// Ошибка синхронизации (данные в безопасности локально, будет повторная попытка).
  error,
}

class SyncStatus {
  const SyncStatus({
    required this.state,
    this.pendingCount = 0,
    this.lastSyncedAt,
    this.errorMessage,
  });

  final SyncState state;
  final int pendingCount;
  final DateTime? lastSyncedAt;
  final String? errorMessage;

  static const SyncStatus initial = SyncStatus(state: SyncState.localOnly);

  SyncStatus copyWith({
    SyncState? state,
    int? pendingCount,
    DateTime? lastSyncedAt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SyncStatus(
      state: state ?? this.state,
      pendingCount: pendingCount ?? this.pendingCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  String get label {
    return switch (state) {
      SyncState.localOnly => 'Локальный режим',
      SyncState.offline => pendingCount > 0
          ? 'Офлайн (в очереди: $pendingCount)'
          : 'Офлайн',
      SyncState.syncing => 'Синхронизация...',
      SyncState.synced => 'Синхронизировано',
      SyncState.error => 'Ошибка синхронизации',
    };
  }
}
