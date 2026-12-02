/// Доменная модель файла-заметки с поддержкой папок, офлайн-редактирования и мягкого удаления.
class Note {
  const Note({
    required this.id,
    this.userId,
    this.folderId,
    required this.title,
    required this.content,
    required this.isPinned,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.isDirty = false,
  });

  /// UUID v4 — генерируется на клиенте, чтобы создавать файлы полностью офлайн.
  final String id;

  /// ID пользователя Supabase (null, если файл создан в локальном гостевом режиме).
  final String? userId;

  /// ID папки (null = «Без папки»).
  final String? folderId;

  final String title;
  final String content;
  final bool isPinned;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// Мягкое удаление: позволяет синхронизировать удаление между устройствами.
  final DateTime? deletedAt;

  /// Локальный флаг: есть несинхронизированные изменения, ожидающие отправки в облако.
  final bool isDirty;

  bool get isDeleted => deletedAt != null;

  bool get isEmpty => title.trim().isEmpty && content.trim().isEmpty;

  String get displayTitle {
    final trimmed = title.trim();
    if (trimmed.isNotEmpty) return trimmed;
    final firstLine = content
        .split('\n')
        .map((line) => line.trim())
        .firstWhere((line) => line.isNotEmpty, orElse: () => '');
    return firstLine.isEmpty ? 'Новый файл' : firstLine;
  }

  String get previewText {
    final trimmedContent = content.trim();
    if (trimmedContent.isEmpty) return 'Пустая заметка';
    return trimmedContent.replaceAll(RegExp(r'\s+'), ' ');
  }

  Note copyWith({
    String? id,
    String? userId,
    bool clearUserId = false,
    String? folderId,
    bool clearFolderId = false,
    String? title,
    String? content,
    bool? isPinned,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    bool? isDirty,
  }) {
    return Note(
      id: id ?? this.id,
      userId: clearUserId ? null : (userId ?? this.userId),
      folderId: clearFolderId ? null : (folderId ?? this.folderId),
      title: title ?? this.title,
      content: content ?? this.content,
      isPinned: isPinned ?? this.isPinned,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isDirty: isDirty ?? this.isDirty,
    );
  }

  /// Сериализация для локальной SQLite БД.
  Map<String, Object?> toLocalMap() {
    return {
      'id': id,
      'user_id': userId,
      'folder_id': folderId,
      'title': title,
      'content': content,
      'is_pinned': isPinned ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'deleted_at': deletedAt?.toUtc().toIso8601String(),
      'is_dirty': isDirty ? 1 : 0,
    };
  }

  factory Note.fromLocalMap(Map<String, Object?> map) {
    return Note(
      id: map['id']! as String,
      userId: map['user_id'] as String?,
      folderId: map['folder_id'] as String?,
      title: (map['title'] as String?) ?? '',
      content: (map['content'] as String?) ?? '',
      isPinned: (map['is_pinned'] as int? ?? 0) == 1,
      createdAt: DateTime.parse(map['created_at']! as String).toUtc(),
      updatedAt: DateTime.parse(map['updated_at']! as String).toUtc(),
      deletedAt: map['deleted_at'] != null
          ? DateTime.parse(map['deleted_at']! as String).toUtc()
          : null,
      isDirty: (map['is_dirty'] as int? ?? 0) == 1,
    );
  }

  /// Сериализация для таблицы `public.notes` в Supabase.
  Map<String, dynamic> toRemoteJson(String ownerUserId) {
    return {
      'id': id,
      'user_id': ownerUserId,
      'folder_id': folderId,
      'title': title,
      'content': content,
      'is_pinned': isPinned,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'deleted_at': deletedAt?.toUtc().toIso8601String(),
    };
  }

  factory Note.fromRemoteJson(Map<String, dynamic> json) {
    return Note(
      id: json['id'] as String,
      userId: json['user_id'] as String?,
      folderId: json['folder_id'] as String?,
      title: (json['title'] as String?) ?? '',
      content: (json['content'] as String?) ?? '',
      isPinned: (json['is_pinned'] as bool?) ?? false,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
      deletedAt: json['deleted_at'] != null
          ? DateTime.parse(json['deleted_at'] as String).toUtc()
          : null,
      isDirty: false,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Note &&
        other.id == id &&
        other.userId == userId &&
        other.folderId == folderId &&
        other.title == title &&
        other.content == content &&
        other.isPinned == isPinned &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt &&
        other.deletedAt == deletedAt &&
        other.isDirty == isDirty;
  }

  @override
  int get hashCode => Object.hash(
        id,
        userId,
        folderId,
        title,
        content,
        isPinned,
        createdAt,
        updatedAt,
        deletedAt,
        isDirty,
      );
}
