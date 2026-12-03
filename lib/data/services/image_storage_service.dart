import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Офлайн-сервис хранения и синхронизации изображений заметок.
///
/// - Все картинки мгновенно сохраняются локально в `<AppSupport>/mikagami_images/`.
/// - В тексте заметки вставляется компактная ссылка `![image](mikagami-img://<uuid>.<ext>)`.
/// - При входе в аккаунт изображения автоматически загружаются в приватный бакет
///   Supabase Storage (`note-images/<user_id>/<fileName>`) и скачиваются на других устройствах.
class ImageStorageService {
  ImageStorageService({
    this._supabaseClient,
    this._customDirectory,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  static const String schemePrefix = 'mikagami-img://';
  static const String bucketName = 'note-images';

  static final RegExp _imageRefPattern = RegExp(
    r'!\[[^\]]*\]\(mikagami-img://([^)\s]+)\)',
  );

  final SupabaseClient? _supabaseClient;
  final Directory? _customDirectory;
  final Uuid _uuid;

  Directory? _resolvedDir;
  final Set<String> _uploadedFiles = {};
  final Map<String, Future<File?>> _inFlightDownloads = {};

  /// Извлекает список имён файлов всех изображений `mikagami-img://...` из текста заметки.
  static List<String> extractImageFileNames(String content) {
    final seen = <String>{};
    final result = <String>[];
    for (final match in _imageRefPattern.allMatches(content)) {
      final name = match.group(1);
      if (name != null && name.isNotEmpty && seen.add(name)) {
        result.add(name);
      }
    }
    return result;
  }

  /// Удаляет ссылку на конкретное изображение из текста заметки.
  static String removeImageReference(String content, String fileName) {
    final escaped = RegExp.escape(fileName);
    final pattern = RegExp(
      r'\n?!\[[^\]]*\]\(mikagami-img://' + escaped + r'\)\n?',
    );
    return content.replaceAll(pattern, '\n').trimRight();
  }

  Future<Directory> _getImagesDirectory() async {
    if (_resolvedDir != null) return _resolvedDir!;
    if (_customDirectory != null) {
      await _customDirectory.create(recursive: true);
      _resolvedDir = _customDirectory;
      return _resolvedDir!;
    }
    final supportDir = await getApplicationSupportDirectory();
    final dir = Directory(p.join(supportDir.path, 'mikagami_images'));
    await dir.create(recursive: true);
    _resolvedDir = dir;
    return dir;
  }

  String _sanitizeExtension(String raw) {
    final clean = raw.replaceFirst('.', '').trim().toLowerCase();
    return switch (clean) {
      'jpg' || 'jpeg' => 'jpg',
      'webp' => 'webp',
      'gif' => 'gif',
      'bmp' => 'bmp',
      _ => 'png',
    };
  }

  String _mimeTypeForExtension(String ext) {
    return switch (ext) {
      'jpg' => 'image/jpeg',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'bmp' => 'image/bmp',
      _ => 'image/png',
    };
  }

  /// Сохраняет изображение из байтов локально и (если есть аккаунт) отправляет в облако.
  /// Возвращает Markdown-сниппет `![image](mikagami-img://<fileName>)`.
  Future<String> saveImageBytes(
    Uint8List bytes, {
    required String extension,
    String? userId,
  }) async {
    final ext = _sanitizeExtension(extension);
    final fileName = '${_uuid.v4()}.$ext';
    final dir = await _getImagesDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);

    if (userId != null) {
      unawaited(uploadLocalImage(fileName, userId: userId));
    }

    return '![image]($schemePrefix$fileName)';
  }

  /// Сохраняет изображение по локальному пути файла.
  Future<String> saveImageFile(
    String sourcePath, {
    String? userId,
  }) async {
    final source = File(sourcePath);
    final bytes = await source.readAsBytes();
    final ext = p.extension(sourcePath);
    return saveImageBytes(bytes, extension: ext, userId: userId);
  }

  /// Возвращает локальный кэшированный файл изображения.
  /// Если файла ещё нет на этом устройстве, скачивает его из Supabase Storage.
  Future<File?> resolveImageFile(
    String fileName, {
    String? userId,
  }) async {
    final safeName = p.basename(fileName);
    final dir = await _getImagesDirectory();
    final localFile = File(p.join(dir.path, safeName));
    if (await localFile.exists()) {
      return localFile;
    }

    final client = _supabaseClient;
    if (client == null || userId == null) return null;

    return _inFlightDownloads.putIfAbsent('$userId/$safeName', () async {
      try {
        final bytes = await client.storage
            .from(bucketName)
            .download('$userId/$safeName');
        await localFile.writeAsBytes(bytes, flush: true);
        _uploadedFiles.add('$userId/$safeName');
        return localFile;
      } catch (_) {
        return null;
      } finally {
        unawaited(
          Future<void>.microtask(
            () => _inFlightDownloads.remove('$userId/$safeName'),
          ),
        );
      }
    });
  }

  /// Загружает локальное изображение в Supabase Storage (с защитой от повторных загрузок).
  Future<void> uploadLocalImage(
    String fileName, {
    required String userId,
  }) async {
    final client = _supabaseClient;
    if (client == null) return;

    final safeName = p.basename(fileName);
    final storagePath = '$userId/$safeName';
    if (_uploadedFiles.contains(storagePath)) return;

    final dir = await _getImagesDirectory();
    final localFile = File(p.join(dir.path, safeName));
    if (!await localFile.exists()) return;

    try {
      final bytes = await localFile.readAsBytes();
      final ext = _sanitizeExtension(p.extension(safeName));
      await client.storage.from(bucketName).uploadBinary(
            storagePath,
            bytes,
            fileOptions: FileOptions(
              upsert: true,
              contentType: _mimeTypeForExtension(ext),
            ),
          );
      _uploadedFiles.add(storagePath);
    } catch (_) {
      // Если нет сети — повторится при следующей синхронизации заметки
    }
  }

  /// Выгружает все локальные изображения, упомянутые в заметке, в облако.
  Future<void> syncNoteImages(
    String content, {
    required String userId,
  }) async {
    if (_supabaseClient == null) return;
    final refs = extractImageFileNames(content);
    for (final fileName in refs) {
      await uploadLocalImage(fileName, userId: userId);
    }
  }
}
