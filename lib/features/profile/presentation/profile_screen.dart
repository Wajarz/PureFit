import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/theme/theme_mode_provider.dart';
import 'package:purefit/core/demo/demo_mode.dart';
import 'package:purefit/features/auth/domain/app_user.dart';
import 'package:purefit/features/auth/domain/auth_validators.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/gamification/presentation/badge_screen.dart';
import 'package:purefit/features/gamification/presentation/check_in_sheet.dart';
import 'package:purefit/features/gamification/presentation/gamification_provider.dart';
import 'package:purefit/features/onboarding/domain/onboarding_options.dart';
import 'package:purefit/features/profile/presentation/account_actions.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/reminders/presentation/reminders_screen.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_jump_dialog.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);
    final gamification = ref.watch(gamificationProvider);
    final user = ref.watch(authUserProvider).valueOrNull;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          TileTheme.hero(
            context,
            _ProfileHeader(
              profile: profile,
              email: user?.email,
              onEdit: () => _openEditSheet(context, ref, profile),
            ),
          ),
          const SizedBox(height: 16),
          _StatsGrid(profile: profile),
          const SizedBox(height: 16),
          _TargetCard(profile: profile),
          const SizedBox(height: 16),
          _GamificationCard(
            state: gamification,
            onCheckIn: () => showCheckInSheet(context),
            onBadges: () => BadgeScreen.open(context),
          ),
          const SizedBox(height: 16),
          const _AppearanceCard(),
          const SizedBox(height: 16),
          _SettingsCard(
            onEdit: () => _openEditSheet(context, ref, profile),
            onExport: () => _showExport(context, ref),
            onChangePassword: user != null && user.isEmailUser
                ? () => _openChangePassword(context)
                : null,
            onAbout: () => showAboutDialog(
              context: context,
              applicationName: 'PureFit',
              applicationVersion: '1.1.0',
              applicationIcon: Icon(Icons.eco_rounded, color: scheme.primary),
              children: const [
                Text(
                  'PureFit membantu kamu mencatat kalori, memantau berat badan, berolahraga, dan berkonsultasi dengan AI Coach. '
                  'Aplikasi ini bukan pengganti layanan medis profesional.',
                ),
              ],
            ),
            logoutLabel: ref.watch(demoModeProvider) ? 'Keluar dari Mode Demo' : 'Keluar',
            onLogout: () => _confirmLogout(context, ref),
          ),
          const SizedBox(height: 14),
          Text(
            'Data kesehatan bersifat sensitif dan hanya bisa diakses oleh akunmu. Jangan bagikan informasi akun kepada orang lain.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, height: 1.4, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  void _openEditSheet(BuildContext context, WidgetRef ref, UserProfile profile) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return _EditProfileSheet(
          profile: profile,
          previous: ref.read(weightProvider).latest,
          onSave: (updated) async {
            final messenger = ScaffoldMessenger.of(context);
            final weightChanged =
                (updated.currentWeightKg - profile.currentWeightKg).abs() > 0.01;
            try {
              await ref.read(userProfileProvider.notifier).saveProfile(updated);
              if (weightChanged) {
                await ref.read(weightProvider.notifier).addEntry(updated.currentWeightKg);
              }
              messenger.showSnackBar(
                const SnackBar(content: Text('Profil berhasil diperbarui.')),
              );
            } catch (_) {
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('Profil diperbarui di perangkat, tapi belum tersimpan ke server.'),
                ),
              );
            }
          },
        );
      },
    );
  }

  void _openChangePassword(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _ChangePasswordSheet(),
    );
  }

  void _showExport(BuildContext context, WidgetRef ref) {
    final profile = ref.read(userProfileProvider);
    final tracking = ref.read(trackingProvider);
    final weightState = ref.read(weightProvider);
    final latestWeight = weightState.currentWeight ?? profile.currentWeightKg;

    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Ringkasan Data'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Nama: ${profile.name}'),
                Text('Usia: ${profile.age} tahun'),
                Text('Tinggi: ${profile.heightCm.toStringAsFixed(0)} cm'),
                Text('Berat terakhir: ${formatDecimal(latestWeight, 1)} kg'),
                Text('BMI: ${formatDecimal(profile.bmi, 1)}'),
                Text('Target kalori: ${formatThousands(profile.dailyCalorieTarget)} kkal'),
                Text('Kalori tercatat hari ini: ${tracking.consumedCalories} kkal'),
                Text('Air minum hari ini: ${tracking.waterMl} ml'),
                if (profile.dietPreferences.isNotEmpty)
                  Text('Preferensi: ${profile.dietPreferences.join(', ')}'),
                if (profile.allergies.isNotEmpty) Text('Alergi: ${profile.allergies.join(', ')}'),
                if (profile.healthConditions.isNotEmpty)
                  Text('Kondisi: ${profile.healthConditions.join(', ')}'),
                const SizedBox(height: 8),
                const AccountActions(),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Tutup'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final demo = ref.read(demoModeProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(demo ? 'Keluar dari Mode Demo?' : 'Keluar dari akun?'),
          content: Text(
            demo
                ? 'Semua data demo (profil, catatan makan, chat) akan dihapus dari perangkat.'
                : 'Datamu tetap tersimpan aman di akun. Kamu bisa masuk lagi kapan saja.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Keluar'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    try {
      await ref.read(authRepositoryProvider).signOut();
    } on AuthFailure catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }
}

class _ProfileHeader extends StatelessWidget {
  final UserProfile profile;
  final String? email;
  final VoidCallback onEdit;

  const _ProfileHeader({required this.profile, required this.email, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final parts = profile.name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final initials =
        parts.isEmpty ? 'PF' : parts.take(2).map((part) => part[0]).join().toUpperCase();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: scheme.surface,
              foregroundColor: scheme.onSurface,
              child: Text(initials, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w500)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge,
                  ),
                  if (email != null)
                    Text(
                      email!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  const SizedBox(height: 4),
                  Text(
                    '${profile.goalLabel} · BMI ${formatDecimal(profile.bmi, 1)}',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.primary),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onEdit,
              tooltip: 'Edit profil',
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  final UserProfile profile;

  const _StatsGrid({required this.profile});

  @override
  Widget build(BuildContext context) {
    return GridView(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: MediaQuery.textScalerOf(context).scale(104),
      ),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _StatBox(
          label: 'BMR',
          value: formatThousands(profile.bmr.round()),
          unit: 'kkal/hari',
          icon: Icons.bolt_outlined,
        ),
        _StatBox(
          label: 'TDEE',
          value: formatThousands(profile.tdee.round()),
          unit: 'kkal/hari',
          icon: Icons.local_fire_department_outlined,
        ),
        _StatBox(
          label: 'Target Kalori',
          value: formatThousands(profile.dailyCalorieTarget),
          unit: 'kkal/hari',
          icon: Icons.flag_outlined,
        ),
        _StatBox(
          label: 'Target Berat',
          value: formatDecimal(profile.targetWeightKg, 1),
          unit: 'kg',
          icon: Icons.monitor_weight_outlined,
        ),
      ],
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final IconData icon;

  const _StatBox({
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: scheme.primary),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: AppTheme.display.copyWith(fontSize: 22, height: 1.1, color: scheme.primary),
            ),
            Text(
              unit,
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TargetCard extends StatelessWidget {
  final UserProfile profile;

  const _TargetCard({required this.profile});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Target & Preferensi',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 10),
            _TargetRow(label: 'Tujuan', value: profile.goalLabel),
            _TargetRow(
              label: 'Target waktu',
              value: '${profile.targetWeeks} minggu',
            ),
            if (profile.goalType == 'weight_loss' && profile.pregnantOrBreastfeeding)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'Saat hamil atau menyusui, PureFit tidak memakai defisit kalori: targetmu sama dengan kebutuhan harian (TDEE). Kebutuhanmu bisa lebih tinggi, jadi diskusikan targetnya dengan dokter atau bidan.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            if (profile.targetWeeksTooShort)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'Dengan target kalori harianmu, perkiraannya sekitar ${profile.estimatedWeeksToTarget} minggu. Lebih pelan juga tidak apa-apa dan lebih mudah dijaga.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            _TargetRow(
              label: 'Level aktivitas',
              value: profile.activityLabel,
            ),
            _TargetRow(
              label: 'Jenis kelamin',
              value: profile.genderLabel,
            ),
            const SizedBox(height: 8),
            Text(
              'Profil ini dipakai untuk menghitung BMR, TDEE, target kalori, dan prediksi berat badan.',
              style: TextStyle(
                fontSize: 11,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TargetRow extends StatelessWidget {
  final String label;
  final String value;

  const _TargetRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GamificationCard extends StatelessWidget {
  final GamificationState state;
  final VoidCallback onCheckIn;
  final VoidCallback onBadges;

  const _GamificationCard({required this.state, required this.onCheckIn, required this.onBadges});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.local_fire_department,
                    color: context.palette.burn),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Streak & Badge',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                  ),
                ),
                Text(
                  '${state.dailyStreak} hari',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _StreakBox(
                    label: 'Streak saat ini',
                    value: '${state.dailyStreak}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StreakBox(
                    label: 'Streak terbaik',
                    value: '${state.totalStreak}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StreakBox(
                    label: 'Badge',
                    value: '${state.badgesEarned}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Level ${state.level.level} · ${state.level.name} · ${state.level.xp} XP',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            if (state.badges.isEmpty)
              Text(
                'Check-in hari ini untuk mendapatkan badge pertamamu.',
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: state.badgeNames
                    .map(
                      (badge) => Chip(
                        avatar: const Icon(Icons.workspace_premium_outlined,
                            size: 14),
                        label: Text(
                          badge,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    )
                    .toList(),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: state.checkedInToday ? null : onCheckIn,
                icon: const Icon(Icons.check_circle_outline),
                label: Text(
                  state.checkedInToday
                      ? 'Sudah Check-in Hari Ini'
                      : 'Check-in Hari Ini',
                ),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: onBadges,
                icon: const Icon(Icons.workspace_premium_outlined),
                label: const Text('Lihat semua badge'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StreakBox extends StatelessWidget {
  final String label;
  final String value;

  const _StreakBox({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _AppearanceCard extends ConsumerWidget {
  const _AppearanceCard();

  static const _options = [
    (ThemeMode.system, 'Ikut HP', Icons.brightness_auto_outlined),
    (ThemeMode.light, 'Terang', Icons.light_mode_outlined),
    (ThemeMode.dark, 'Gelap', Icons.dark_mode_outlined),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(themeModeProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Tampilan', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (mode, label, icon) in _options)
                  ChoiceChip(
                    avatar: Icon(icon, size: 18),
                    label: Text(label),
                    selected: selected == mode,
                    showCheckmark: false,
                    onSelected: (_) => ref.read(themeModeProvider.notifier).select(mode),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final VoidCallback onEdit;
  final VoidCallback onExport;
  final VoidCallback? onChangePassword;
  final VoidCallback onAbout;
  final VoidCallback onLogout;
  final String logoutLabel;

  const _SettingsCard({
    required this.logoutLabel,
    required this.onEdit,
    required this.onExport,
    required this.onChangePassword,
    required this.onAbout,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit Profil'),
            subtitle: const Text('Data tubuh, target, dan preferensi'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onEdit,
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Lihat Ringkasan Data'),
            subtitle: const Text('Pratinjau data pribadi'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onExport,
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Pengingat'),
            subtitle: const Text('Makan, minum, olahraga, timbang, check-in'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const RemindersScreen()),
            ),
          ),
          if (onChangePassword != null) ...[
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.lock_reset_rounded),
              title: const Text('Ubah Password'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onChangePassword,
            ),
          ],
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Tentang PureFit'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onAbout,
          ),
          const Divider(height: 1),
          ListTile(
            leading: Icon(Icons.logout_rounded, color: scheme.error),
            title: Text(
              logoutLabel,
              style: TextStyle(color: scheme.error, fontWeight: FontWeight.w500),
            ),
            onTap: onLogout,
          ),
        ],
      ),
    );
  }
}

class _ChangePasswordSheet extends ConsumerStatefulWidget {
  const _ChangePasswordSheet();

  @override
  ConsumerState<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends ConsumerState<_ChangePasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).updatePassword(_passwordController.text);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(content: Text('Password berhasil diubah.')));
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
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ubah password', style: theme.textTheme.titleLarge),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password baru',
                prefixIcon: Icon(Icons.lock_outline_rounded),
              ),
              validator: AuthValidators.newPassword,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _confirmController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Ulangi password baru',
                prefixIcon: Icon(Icons.lock_reset_rounded),
              ),
              validator: (value) =>
                  value != _passwordController.text ? 'Password tidak sama.' : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error, fontSize: 13)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      )
                    : const Text('Simpan password'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  final UserProfile profile;
  final WeightEntry? previous;
  final Future<void> Function(UserProfile profile) onSave;

  const _EditProfileSheet({required this.profile, required this.previous, required this.onSave});

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _ageController;
  late final TextEditingController _heightController;
  late final TextEditingController _weightController;
  late final TextEditingController _targetController;
  late final TextEditingController _weeksController;

  late String _gender;
  late String _activityLevel;
  late String _goalType;
  late final Set<String> _preferences;
  late final Set<String> _allergies;
  late final Set<String> _conditions;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    _nameController = TextEditingController(text: profile.name);
    _ageController = TextEditingController(text: '${profile.age}');
    _heightController =
        TextEditingController(text: profile.heightCm.toStringAsFixed(0));
    _weightController =
        TextEditingController(text: formatDecimal(profile.currentWeightKg, 1));
    _targetController = TextEditingController(
      text: formatDecimal(profile.targetWeightKg, 1),
    );
    _weeksController = TextEditingController(text: '${profile.targetWeeks}');
    _gender = profile.gender;
    _activityLevel = profile.activityLevel;
    _goalType = profile.goalType;
    _preferences = {...profile.dietPreferences};
    _allergies = {...profile.allergies};
    _conditions = {...profile.healthConditions};
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    _targetController.dispose();
    _weeksController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final age = int.tryParse(_ageController.text.trim());
    final height =
        double.tryParse(_heightController.text.replaceAll(',', '.'));
    final weight =
        double.tryParse(_weightController.text.replaceAll(',', '.'));
    final target =
        double.tryParse(_targetController.text.replaceAll(',', '.'));
    final weeks = int.tryParse(_weeksController.text.trim());

    if (name.isEmpty ||
        age == null ||
        height == null ||
        weight == null ||
        target == null ||
        weeks == null) {
      setState(() => _error = 'Lengkapi semua data dengan angka yang valid.');
      return;
    }
    if (age < 13 || age > 100) {
      setState(() => _error = 'Usia harus antara 13 dan 100 tahun.');
      return;
    }
    if (height < OnboardingRules.minHeightCm ||
        height > OnboardingRules.maxHeightCm) {
      setState(() => _error = 'Tinggi harus antara 120 dan 220 cm.');
      return;
    }
    final maintain = _goalType == 'maintain';
    bool badKg(double v) =>
        v < OnboardingRules.minWeightKg || v > OnboardingRules.maxWeightKg;
    if (badKg(weight) || (!maintain && badKg(target))) {
      setState(() => _error = 'Berat harus antara 30 dan 200 kg.');
      return;
    }
    if (weeks < OnboardingRules.minWeeks || weeks > OnboardingRules.maxWeeks) {
      setState(() => _error = 'Target waktu harus antara 4 dan 104 minggu.');
      return;
    }
    final problem = OnboardingRules.targetProblem(
      goalType: _goalType,
      heightCm: height,
      currentKg: weight,
      targetKg: target,
      weeks: weeks,
    );
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    if ((weight - widget.profile.currentWeightKg).abs() > 0.01 &&
        !await confirmWeightJump(context, previous: widget.previous, newWeightKg: weight)) {
      return;
    }
    if (!mounted) return;

    widget.onSave(
      widget.profile.copyWith(
        name: name,
        age: age,
        gender: _gender,
        heightCm: height,
        currentWeightKg: weight,
        activityLevel: _activityLevel,
        goalType: _goalType,
        targetWeightKg: maintain ? weight : target,
        targetWeeks: weeks,
        dietPreferences: _preferences.toList(),
        allergies: _allergies.toList(),
        healthConditions: _conditions.toList(),
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 4,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Edit Profil',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nama'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ageController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Usia'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _heightController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Tinggi (cm)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _weightController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'Berat (kg)'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _targetController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'Target (kg)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _gender,
                    decoration: const InputDecoration(labelText: 'Gender'),
                    items: const [
                      DropdownMenuItem(value: 'female', child: Text('Perempuan')),
                      DropdownMenuItem(value: 'male', child: Text('Laki-laki')),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _gender = value);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _weeksController,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Target (minggu)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _activityLevel,
              decoration: const InputDecoration(labelText: 'Level aktivitas'),
              items: const [
                DropdownMenuItem(
                    value: 'sedentary', child: Text('Jarang bergerak')),
                DropdownMenuItem(
                    value: 'lightly_active', child: Text('Aktif ringan')),
                DropdownMenuItem(
                    value: 'moderately_active', child: Text('Aktif sedang')),
                DropdownMenuItem(
                    value: 'very_active', child: Text('Sangat aktif')),
                DropdownMenuItem(
                    value: 'extra_active', child: Text('Ekstra aktif')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _activityLevel = value);
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _goalType,
              decoration: const InputDecoration(labelText: 'Tujuan'),
              items: const [
                DropdownMenuItem(
                    value: 'weight_loss', child: Text('Menurunkan berat')),
                DropdownMenuItem(
                    value: 'maintain', child: Text('Menjaga berat')),
                DropdownMenuItem(
                    value: 'weight_gain', child: Text('Menaikkan berat')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _goalType = value);
              },
            ),
            const SizedBox(height: 14),
            _ChipEditor(
              title: 'Preferensi makanan',
              options: OnboardingOptions.dietPreferences,
              selected: _preferences,
              onChanged: () => setState(() {}),
            ),
            _ChipEditor(
              title: 'Alergi / pantangan',
              options: OnboardingOptions.allergies,
              selected: _allergies,
              onChanged: () => setState(() {}),
            ),
            _ChipEditor(
              title: 'Kondisi kesehatan',
              options: OnboardingOptions.healthConditions,
              selected: _conditions,
              onChanged: () => setState(() {}),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(fontSize: 12, color: scheme.error),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Simpan Profil'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipEditor extends StatelessWidget {
  final String title;
  final List<String> options;
  final Set<String> selected;
  final VoidCallback onChanged;

  const _ChipEditor({
    required this.title,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final option in options)
                FilterChip(
                  label: Text(option),
                  selected: selected.contains(option),
                  onSelected: (value) {
                    if (value) {
                      selected.add(option);
                    } else {
                      selected.remove(option);
                    }
                    onChanged();
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
