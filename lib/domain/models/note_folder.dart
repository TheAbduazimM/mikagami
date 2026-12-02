/// Папка для группировки нескольких файлов-заметок (как в «Заметках»).
class NoteFolder {
  const NoteFolder({
    required this.id,
    this.userId,
    required this.name,
    this.colorHex = '#4F46E5',
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.isDirty = false,
  });

  final String id;
  final String? userId;
  final String name;
  final String colorHex;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final bool isDirty;

  bool get isDeleted => deletedAt != null;

  NoteFolder copyWith({
    String? id,
    String? userId,
    bool clearUserId = false,
    String? name,
    String? colorHex,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    bool? isDirty,
  }) {
    return NoteFolder(
      id: id ?? this.id,
      userId: clearUserId ? null : (userId ?? this.userId),
      name: name ?? this.name,
      colorHex: colorHex ?? this.colorHex,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isDirty: isDirty ?? this.isDirty,
    );
  }

  Map<String, Object?> toLocalMap() {
    return {
      'id': id,
      'user_id': userId,
      'name': name,
      'color_hex': colorHex,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'deleted_at': deletedAt?.toUtc().toIso8601String(),
      'is_dirty': isDirty ? 1 : 0,
    };
  }

  factory NoteFolder.fromLocalMap(Map<String, Object?> map) {
    return NoteFolder(
      id: map['id']! as String,
      userId: map['user_id'] as String?,
      name: (map['name'] as String?) ?? 'Новая папка',
      colorHex: (map['color_hex'] as String?) ?? '#4F46E5',
      createdAt: DateTime.parse(map['created_at']! as String).toUtc(),
      updatedAt: DateTime.parse(map['updated_at']! as String).toUtc(),
      deletedAt: map['deleted_at'] != null
          ? DateTime.parse(map['deleted_at']! as String).toUtc()
          : null,
      isDirty: (map['is_dirty'] as int? ?? 0) == 1,
    );
  }

  Map<String, dynamic> toRemoteJson(String ownerUserId) {
    return {
      'id': id,
      'user_id': ownerUserId,
      'name': name,
      'color_hex': colorHex,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'deleted_at': deletedAt?.toUtc().toIso8601String(),
    };
  }

  factory NoteFolder.fromRemoteJson(Map<String, dynamic> json) {
    return NoteFolder(
      id: json['id'] as String,
      userId: json['user_id'] as String?,
      name: (json['name'] as String?) ?? 'Новая папка',
      colorHex: (json['color_hex'] as String?) ?? '#4F46E5',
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
    return other is NoteFolder &&
        other.id == id &&
        other.userId == userId &&
        other.name == name &&
        other.colorHex == colorHex &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt &&
        other.deletedAt == deletedAt &&
        other.isDirty == isDirty;
  }

  @override
  int get hashCode => Object.hash(
        id,
        userId,
        name,
        colorHex,
        createdAt,
        updatedAt,
        deletedAt,
        isDirty,
      );
}
