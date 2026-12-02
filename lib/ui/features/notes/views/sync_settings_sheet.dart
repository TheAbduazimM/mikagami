import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/app_version.dart';
import '../../../../data/services/update_service.dart';
import '../../../core/update_dialog.dart';
import '../view_models/notes_view_model.dart';

/// Профиль аккаунта и состояние синхронизации (без служебных деталей сервера).
class SyncSettingsSheet extends StatefulWidget {
  const SyncSettingsSheet({
    super.key,
    required this.viewModel,
    this.onOpenAuthScreen,
  });

  final NotesViewModel viewModel;
  final VoidCallback? onOpenAuthScreen;

  @override
  State<SyncSettingsSheet> createState() => _SyncSettingsSheetState();
}

class _SyncSettingsSheetState extends State<SyncSettingsSheet> {
  late final TextEditingController _displayNameController;
  final TextEditingController _newPasswordController = TextEditingController();
  final UpdateService _updateService = UpdateService();

  bool _isBusy = false;
  bool _isCheckingUpdate = false;
  String? _message;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _displayNameController = TextEditingController(
      text: widget.viewModel.currentUser?.displayName ?? '',
    );
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  Future<void> _saveProfileName() async {
    final name = _displayNameController.text.trim();
    if (name.isEmpty) {
      setState(() {
        _isError = true;
        _message = 'Имя профиля не может быть пустым.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _message = null;
    });

    try {
      await widget.viewModel.updateDisplayName(name);
      if (mounted) {
        setState(() {
          _isError = false;
          _message = 'Имя профиля обновлено.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isError = true;
          _message = 'Ошибка обновления профиля: $error';
        });
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _changePassword() async {
    final newPassword = _newPasswordController.text;
    if (newPassword.length < 6) {
      setState(() {
        _isError = true;
        _message = 'Новый пароль должен содержать минимум 6 символов.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _message = null;
    });

    try {
      await widget.viewModel.updatePassword(newPassword);
      _newPasswordController.clear();
      if (mounted) {
        setState(() {
          _isError = false;
          _message = 'Пароль успешно изменён.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isError = true;
          _message = 'Не удалось изменить пароль: $error';
        });
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _checkForUpdatesManually() async {
    setState(() {
      _isCheckingUpdate = true;
      _message = null;
    });
    try {
      final update = await _updateService.checkForUpdate(rethrowOnError: true);
      if (!mounted) return;
      if (update != null) {
        await showAppUpdateDialog(
          context,
          info: update,
          updateService: _updateService,
        );
      } else {
        setState(() {
          _isError = false;
          _message = 'Установлена последняя версия Mikagami v${AppVersion.current}.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isError = true;
          _message = 'Не удалось проверить обновления. Проверь подключение к интернету.';
        });
      }
    } finally {
      if (mounted) setState(() => _isCheckingUpdate = false);
    }
  }

  Future<void> _signOut() async {
    setState(() {
      _isBusy = true;
      _message = null;
    });
    try {
      await widget.viewModel.authService.signOut();
      if (mounted) {
        setState(() {
          _isError = false;
          _message =
              'Вы вышли из аккаунта. Файлы этого аккаунта скрыты до повторного входа.';
        });
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final user = widget.viewModel.currentUser;
        final status = widget.viewModel.syncStatus;

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.account_circle_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Аккаунт',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (_message != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (_isError ? theme.colorScheme.error : Colors.green)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _message!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: _isError
                            ? theme.colorScheme.error
                            : Colors.green.shade700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (user != null) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: theme.colorScheme.primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                            child: Text(
                              user.initials,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user.effectiveName,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  user.email,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonal(
                            onPressed: _isBusy ? null : _signOut,
                            child: const Text('Выйти'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      'Настройки профиля и пароль',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    children: [
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _displayNameController,
                              decoration: const InputDecoration(
                                labelText: 'Имя профиля',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            onPressed: _isBusy ? null : _saveProfileName,
                            child: const Text('Сохранить'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _newPasswordController,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'Новый пароль (мин. 6 символов)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            onPressed: _isBusy ? null : _changePassword,
                            child: const Text('Сменить'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ] else if (widget.viewModel.isCloudConfigured) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Вы в локальном режиме',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Войди или создай аккаунт, чтобы синхронизировать папки и файлы между Windows и Android.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onOpenAuthScreen?.call();
                              },
                              icon: const Icon(Icons.login_rounded),
                              label: const Text('Войти или создать аккаунт'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Автономная локальная сборка',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Все папки и файлы хранятся только на этом устройстве. Облачная синхронизация в публичной сборке отключена.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Статус: ${status.label}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Папок: ${widget.viewModel.folders.length}  •  Файлов: ${widget.viewModel.totalNotesCount}',
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          'Ожидает отправки: ${status.pendingCount}',
                          style: theme.textTheme.bodySmall,
                        ),
                        if (status.lastSyncedAt != null)
                          Text(
                            'Последняя синхронизация: ${DateFormat('dd.MM.yyyy, HH:mm:ss').format(status.lastSyncedAt!.toLocal())}',
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.system_update_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Обновления Mikagami'),
                    subtitle: const Text('Текущая версия: v${AppVersion.current}'),
                    trailing: FilledButton.tonal(
                      onPressed: _isCheckingUpdate
                          ? null
                          : _checkForUpdatesManually,
                      child: _isCheckingUpdate
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Проверить'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
