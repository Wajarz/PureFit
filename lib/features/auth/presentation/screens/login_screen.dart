import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/config/app_config.dart';
import 'package:purefit/core/demo/demo_mode.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/auth/domain/app_user.dart';
import 'package:purefit/features/auth/domain/auth_validators.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/auth/presentation/screens/register_screen.dart';
import 'package:purefit/features/auth/presentation/widgets/auth_scaffold.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  bool _googleLoading = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).signInWithEmail(
            email: _emailController.text,
            password: _passwordController.text,
          );
    } on AuthFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _google() async {
    setState(() {
      _googleLoading = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    } on AuthFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  void _openForgotPassword() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ForgotPasswordSheet(initialEmail: _emailController.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AuthScaffold(
      title: 'Selamat datang kembali',
      subtitle: 'Masuk untuk melanjutkan kebiasaan sehatmu hari ini.',
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) FormErrorBanner(message: _error!),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Email',
                  hintText: 'nama@email.com',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
                validator: AuthValidators.email,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscure,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'Tampilkan password' : 'Sembunyikan password',
                    icon: Icon(_obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                validator: AuthValidators.loginPassword,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _openForgotPassword,
                  child: const Text('Lupa password?'),
                ),
              ),
              const SizedBox(height: 4),
              LoadingButton(
                label: 'Masuk',
                loading: _loading,
                onPressed: _submit,
              ),
              const OrDivider(),
              GoogleSignInButton(onPressed: _google, loading: _googleLoading),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Belum punya akun?',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const RegisterScreen()),
                    ),
                    child: const Text('Daftar gratis'),
                  ),
                ],
              ),
              if (AppConfig.demoEnabled) ...[
                const Divider(height: 24),
                TextButton.icon(
                  onPressed: () => ref.read(demoModeProvider.notifier).state = true,
                  icon: const Icon(Icons.play_circle_outline_rounded),
                  label: const Text('Coba Mode Demo (tanpa akun)'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet untuk mengirim email reset password.
class ForgotPasswordSheet extends ConsumerStatefulWidget {
  final String initialEmail;

  const ForgotPasswordSheet({super.key, this.initialEmail = ''});

  @override
  ConsumerState<ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends ConsumerState<ForgotPasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController =
      TextEditingController(text: widget.initialEmail);
  bool _loading = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).sendPasswordReset(_emailController.text);
      if (mounted) setState(() => _sent = true);
    } on AuthFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 250),
        child: _sent
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconBadge(
                    icon: Icons.mark_email_read_outlined,
                    color: theme.colorScheme.primary,
                    size: 64,
                  ),
                  const SizedBox(height: 16),
                  Text('Cek email kamu', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(
                    'Jika ${_emailController.text.trim()} terdaftar, kami sudah mengirim tautan untuk mengatur ulang password. '
                    'Setelah membuka tautan, kamu bisa mengganti password di menu Profil.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Mengerti'),
                    ),
                  ),
                ],
              )
            : Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Lupa password?', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(
                      'Masukkan email akunmu. Kami akan mengirim tautan untuk membuat password baru.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_error != null) FormErrorBanner(message: _error!),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.mail_outline_rounded),
                      ),
                      validator: AuthValidators.email,
                      onFieldSubmitted: (_) => _send(),
                    ),
                    const SizedBox(height: 16),
                    LoadingButton(
                      label: 'Kirim tautan reset',
                      loading: _loading,
                      onPressed: _send,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
