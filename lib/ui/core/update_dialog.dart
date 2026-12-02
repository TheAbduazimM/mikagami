import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/services/update_service.dart';

Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppUpdateInfo info,
  required UpdateService updateService,
}) {
  final theme = Theme.of(context);

  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: Icon(
        Icons.system_update_rounded,
        size: 32,
        color: theme.colorScheme.primary,
      ),
      title: Text('Доступно обновление v${info.latestVersion}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 300),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Вышла новая версия Mikagami! Пожалуйста, обновитесь.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Установлена: v${info.currentVersion}  →  Новая: v${info.latestVersion}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (info.releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    info.releaseNotes,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Позже'),
        ),
        FilledButton.icon(
          onPressed: () {
            Navigator.of(dialogContext).pop();
            unawaited(updateService.launchDownload(info));
          },
          icon: const Icon(Icons.download_rounded, size: 18),
          label: const Text('Скачать обновление'),
        ),
      ],
    ),
  );
}
