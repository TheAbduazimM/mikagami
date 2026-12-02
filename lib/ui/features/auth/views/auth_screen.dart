import 'package:material_ui/material_ui.dart';

import '../../notes/view_models/notes_view_model.dart';

/// Экран входа и регистрации аккаунта Mikagami.
class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.viewModel,
    required this.onContinueLocally,
    required this.onAuthenticated,
  });

  final NotesViewModel viewModel;
  final VoidCallback onContinueLocally;
  final VoidCallback onAuthenticated;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isRegisterMode = false;
  bool _obscurePassword = true;
  bool _isBusy = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitAuth() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final name = _nameController.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _isError = true;
        _statusMessage = 'Введи корректный email.';
      });
      return;
    }
    if (password.length < 6) {
      setState(() {
        _isError = true;
        _statusMessage = 'Пароль должен содержать минимум 6 символов.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });

    try {
      if (_isRegisterMode) {
        final user = await widget.viewModel.authService.signUp(
          email: email,
          password: password,
          displayName: name,
        );
        if (!mounted) return;
        if (user != null) {
          widget.onAuthenticated();
        } else {
          setState(() {
            _isError = false;
            _statusMessage =
                'Аккаунт создан! Подтверди email по ссылке из письма, затем войди.';
            _isRegisterMode = false;
          });
        }
      } else {
        await widget.viewModel.authService.signIn(
          email: email,
          password: password,
        );
        if (mounted) {
          widget.onAuthenticated();
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = 'Ошибка входа: $error';
        });
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isConfigured = widget.viewModel.isCloudConfigured;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.asset(
                            'assets/logo.png',
                            width: 68,
                            height: 68,
                            errorBuilder: (context, error, stackTrace) => Icon(
                              Icons.sticky_note_2_rounded,
                              size: 48,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Mikagami',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _isRegisterMode
                            ? 'Создай аккаунт для синхронизации файлов между Windows и Android'
                            : 'Войди в аккаунт, чтобы синхронизировать папки и заметки между устройствами',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 20),

                      if (_statusMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: (_isError
                                    ? theme.colorScheme.error
                                    : Colors.green)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _statusMessage!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: _isError
                                  ? theme.colorScheme.error
                                  : Colors.green.shade700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      if (isConfigured) ...[
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment<bool>(
                              value: false,
                              label: Text('Вход'),
                              icon: Icon(Icons.login_rounded),
                            ),
                            ButtonSegment<bool>(
                              value: true,
                              label: Text('Регистрация'),
                              icon: Icon(Icons.person_add_alt_1_rounded),
                            ),
                          ],
                          selected: {_isRegisterMode},
                          onSelectionChanged: (selection) {
                            setState(() {
                              _isRegisterMode = selection.first;
                              _statusMessage = null;
                            });
                          },
                        ),
                        const SizedBox(height: 16),

                        if (_isRegisterMode) ...[
                          TextField(
                            controller: _nameController,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Имя (отображается в профиле)',
                              prefixIcon: Icon(Icons.badge_outlined),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],

                        TextField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),

                        TextField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          onSubmitted: (_) => _submitAuth(),
                          decoration: InputDecoration(
                            labelText: 'Пароль',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              tooltip: _obscurePassword
                                  ? 'Показать пароль'
                                  : 'Скрыть пароль',
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),

                        FilledButton(
                          onPressed: _isBusy ? null : _submitAuth,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: _isBusy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    _isRegisterMode
                                        ? 'Создать аккаунт'
                                        : 'Войти в аккаунт',
                                  ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      const Divider(),
                      const SizedBox(height: 8),

                      OutlinedButton.icon(
                        onPressed: _isBusy ? null : widget.onContinueLocally,
                        icon: const Icon(Icons.offline_bolt_outlined),
                        label: const Text('Продолжить локально без аккаунта'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
