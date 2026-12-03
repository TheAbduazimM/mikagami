import 'dart:io';

import 'package:flutter/services.dart';

/// Управляет нативным полноэкранным режимом окна Windows через Win32 MethodChannel.
class WindowFullscreenService {
  static const MethodChannel _channel = MethodChannel('mikagami/window');

  static Future<void> setFullScreen(bool enabled) async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod<bool>('setFullScreen', enabled);
    } on MissingPluginException {
      // Игнорируем в виджет-тестах или на платформах без нативного канала
    } on PlatformException {
      // Не прерываем работу UI, если ОС не разрешила смену состояния окна
    }
  }
}
