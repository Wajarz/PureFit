import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/auth/data/auth_repository.dart';
import 'package:purefit/features/auth/domain/app_user.dart';
import 'package:purefit/features/auth/domain/auth_validators.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/auth/presentation/widgets/auth_scaffold.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  bool _googleLoading = false;
  String? _error;
  int _strength = 0;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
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
      final result = await ref.read(authRepositoryProvider).signUpWithEmail(
            email: _emailController.text,
            password: _passwordController.text,
            fullName: _nameController.text,
          );
      if (!mounted) return;
      if (result == SignUpResult.needsEmailConfirmation) {
        await _showConfirmEmailDialog();
        if (mounted) Navigator.of(context).pop();
      }
      // Jika langsung login, AuthGate di bawah otomatis pindah ke onboarding
      // dan listener di build() menutup layar ini.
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

  Future<void> _showConfirmEmailDialog() {
    return showDialog<void>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        return AlertDialog(
          icon: IconBadge(
            icon: Icons.mark_email_unread_outlined,
            color: theme.colorScheme.primary,
            size: 56,
          ),
          title: const Text('Konfirmasi email kamu'),
          content: Text(
            'Kami mengirim tautan konfirmasi ke ${_emailController.text.trim()}. '
            'Buka tautan tersebut, lalu masuk dengan email dan password yang baru kamu buat.',
            textAlign: TextAlign.center,
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Oke, saya cek'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Tutup layar ini begitu user berhasil login (email langsung aktif atau Google).
    ref.listen(authUserProvider, (previous, next) {
      if (next.valueOrNull != null && mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });

    final scheme = Theme.of(context).colorScheme;

    return AuthScaffold(
      title: 'Buat akun PureFit',
      subtitle: 'Gratis. Mulai catat makan, olahraga, dan progresmu.',
      showBack: true,
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) FormErrorBanner(message: _error!),
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(
                  labelText: 'Nama panggilan',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: AuthValidators.fullName,
              ),
              const SizedBox(height: 14),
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
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                onChanged: (value) => setState(
                  () => _strength = AuthValidators.passwordStrength(value),
                ),
                decoration: InputDecoration(
                  labelText: 'Password',
                  helperText: 'Minimal 8 karakter, kombinasi huruf & angka',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'Tampilkan password' : 'Sembunyikan password',
                    icon: Icon(_obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                validator: AuthValidators.newPassword,
              ),
              if (_passwordController.text.isNotEmpty)
                PasswordStrengthBar(strength: _strength),
              const SizedBox(height: 14),
              TextFormField(
                controller: _confirmController,
                obscureText: _obscure,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: 'Ulangi password',
                  prefixIcon: Icon(Icons.lock_reset_rounded),
                ),
                validator: (value) => value != _passwordController.text
                    ? 'Password tidak sama.'
                    : null,
              ),
              const SizedBox(height: 20),
              LoadingButton(
                label: 'Daftar',
                loading: _loading,
                onPressed: _submit,
              ),
              const OrDivider(),
              GoogleSignInButton(onPressed: _google, loading: _googleLoading),
              const SizedBox(height: 14),
              Text(
                'Dengan mendaftar, kamu menyetujui pemrosesan data sesuai Kebijakan Privasi PureFit. '
                'Data kesehatanmu hanya bisa diakses olehmu.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.4,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Sudah punya akun?',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Text('Masuk'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
