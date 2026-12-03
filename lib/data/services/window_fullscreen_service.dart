import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

class ClipboardImageData {
  const ClipboardImageData({
    required this.bytes,
    required this.extension,
  });

  final Uint8List bytes;
  final String extension;
}

/// Нативный мост между Flutter и Windows/Android:
/// - Полноэкранный режим окна Windows (`setFullScreen`)
/// - Чтение изображений из буфера обмена (Windows: скриншоты + файлы, Android: image/* URI)
/// - Drag-and-Drop изображений на окно Windows (`onFilesDropped`)
class WindowFullscreenService {
  static const MethodChannel _channel = MethodChannel('mikagami/window');
  static final StreamController<List<String>> _droppedFilesController =
      StreamController<List<String>>.broadcast();
  static bool _handlerRegistered = false;

  static void ensureInitialized() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onFilesDropped') {
        final raw = call.arguments;
        if (raw is List) {
          final paths = raw.whereType<String>().toList();
          if (paths.isNotEmpty && !_droppedFilesController.isClosed) {
            _droppedFilesController.add(paths);
          }
        }
      }
      return null;
    });
  }

  static Stream<List<String>> get onFilesDropped {
    ensureInitialized();
    return _droppedFilesController.stream;
  }

  static Future<void> setFullScreen(bool enabled) async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod<bool>('setFullScreen', enabled);
    } on MissingPluginException {
      // Игнорируем в виджет-тестах или на платформах без нативного канала
    } on PlatformException {
      // Не прерываем работу UI
    }
  }

  /// Проверяет буфер обмена ОС на наличие картинки (скриншот или скопированный файл).
  static Future<ClipboardImageData?> getClipboardImage() async {
    if (!Platform.isWindows && !Platform.isAndroid) return null;
    try {
      final raw = await _channel.invokeMethod<dynamic>('getClipboardImage');
      if (raw is! Map) return null;

      final path = raw['path'];
      if (path is String && path.isNotEmpty) {
        final file = File(path);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          final ext = p.extension(path).replaceFirst('.', '').toLowerCase();
          return ClipboardImageData(
            bytes: bytes,
            extension: ext.isEmpty ? 'png' : ext,
          );
        }
      }

      final rawBytes = raw['bytes'];
      if (rawBytes is Uint8List && rawBytes.isNotEmpty) {
        final ext = (raw['extension'] as String?)?.toLowerCase() ?? 'png';
        return ClipboardImageData(bytes: rawBytes, extension: ext);
      }
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
    return null;
  }
}
