import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/gamification/presentation/gamification_provider.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);
    final gamification = ref.watch(gamificationProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _ProfileHeader(
            profile: profile,
            onEdit: () => _openEditSheet(context, ref, profile),
          ),
          const SizedBox(height: 16),
          _StatsGrid(profile: profile),
          const SizedBox(height: 16),
          _TargetCard(profile: profile),
          const SizedBox(height: 16),
          _GamificationCard(
            state: gamification,
            onCheckIn: () {
              final success =
                  ref.read(gamificationProvider.notifier).checkIn();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    success
                        ? 'Check-in berhasil! Streak kamu sekarang ${ref.read(gamificationProvider).dailyStreak} hari.'
                        : 'Kamu sudah check-in hari ini. Sampai jumpa besok!',
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          _SettingsCard(
            onEdit: () => _openEditSheet(context, ref, profile),
            onExport: () => _showExport(context, ref),
            onDeleteData: () => _confirmDeleteLocalData(context, ref),
            onAbout: () => showAboutDialog(
              context: context,
              applicationName: 'PureFit',
              applicationVersion: '1.0.0',
              applicationIcon: Icon(Icons.spa_outlined, color: scheme.primary),
              children: const [
                Text(
                  'PureFit membantu kamu mencatat kalori, memantau berat badan, berolahraga, dan berkonsultasi dengan AI Coach. '
                  'Aplikasi ini bukan pengganti layanan medis profesional.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Data kesehatan bersifat sensitif. Jangan bagikan informasi akun atau data tubuhmu kepada orang lain.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              height: 1.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  void _openEditSheet(
    BuildContext context,
    WidgetRef ref,
    UserProfile profile,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return _EditProfileSheet(
          profile: profile,
          onSave: (updated) {
            ref.read(userProfileProvider.notifier).updateProfile(updated);
            ref
                .read(trackingProvider.notifier)
                .setTargetCalories(updated.dailyCalorieTarget);
            if ((updated.currentWeightKg - profile.currentWeightKg).abs() >
                0.01) {
              ref
                  .read(weightProvider.notifier)
                  .addEntry(updated.currentWeightKg);
            }
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Profil berhasil diperbarui.')),
            );
          },
        );
      },
    );
  }

  void _showExport(BuildContext context, WidgetRef ref) {
    final profile = ref.read(userProfileProvider);
    final tracking = ref.read(trackingProvider);
    final weightState = ref.read(weightProvider);
    final latestWeight =
        weightState.currentWeight ?? profile.currentWeightKg;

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
                Text('Berat terakhir: ${latestWeight.toStringAsFixed(1)} kg'),
                Text('BMI: ${profile.bmi.toStringAsFixed(1)}'),
                Text('Target kalori: ${profile.dailyCalorieTarget} kcal'),
                Text('Kalori tercatat hari ini: ${tracking.consumedCalories} kcal'),
                Text('Air minum hari ini: ${tracking.waterMl} ml'),
                const SizedBox(height: 8),
                const Text(
                  'Export ke file PDF/CSV akan tersedia setelah integrasi penyimpanan lokal dan autentikasi selesai.',
                  style: TextStyle(fontSize: 11),
                ),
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

  void _confirmDeleteLocalData(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Data Lokal?'),
          content: const Text(
            'Catatan makanan, air, olahraga, dan riwayat berat di perangkat ini akan dihapus. Profil dasar tetap disimpan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                ref.read(trackingProvider.notifier).resetDay();
                ref.read(weightProvider.notifier).clear();
                Navigator.of(dialogContext).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Data lokal berhasil dihapus.')),
                );
              },
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final UserProfile profile;
  final VoidCallback onEdit;

  const _ProfileHeader({required this.profile, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initials = profile.name.trim().isEmpty
        ? 'PF'
        : profile.name
            .trim()
            .split(RegExp(r'\s+'))
            .take(2)
            .map((part) => part[0])
            .join()
            .toUpperCase();

    return Card(
      color: scheme.primary,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: scheme.onPrimary.withValues(alpha: 0.18),
              child: Text(
                initials,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: scheme.onPrimary,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.name,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: scheme.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    profile.goalLabel,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onPrimary.withValues(alpha: 0.80),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: scheme.onPrimary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'BMI ${profile.bmi.toStringAsFixed(1)} · ${profile.bmiCategory}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: scheme.onPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onEdit,
              tooltip: 'Edit profil',
              icon: Icon(Icons.edit_outlined, color: scheme.onPrimary),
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
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.75,
      children: [
        _StatBox(
          label: 'BMR',
          value: '${profile.bmr.round()}',
          unit: 'kcal/hari',
          icon: Icons.bolt_outlined,
        ),
        _StatBox(
          label: 'TDEE',
          value: '${profile.tdee.round()}',
          unit: 'kcal/hari',
          icon: Icons.local_fire_department_outlined,
        ),
        _StatBox(
          label: 'Target Kalori',
          value: '${profile.dailyCalorieTarget}',
          unit: 'kcal/hari',
          icon: Icons.flag_outlined,
        ),
        _StatBox(
          label: 'Target Berat',
          value: profile.targetWeightKg.toStringAsFixed(1),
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
                      fontSize: 10,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                height: 1,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              unit,
              style: TextStyle(
                fontSize: 9,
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
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            _TargetRow(label: 'Tujuan', value: profile.goalLabel),
            _TargetRow(
              label: 'Target waktu',
              value: '${profile.targetWeeks} minggu',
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
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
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

  const _GamificationCard({required this.state, required this.onCheckIn});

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
                    color: Colors.orange.shade600),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Streak & Badge',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  '${state.dailyStreak} hari',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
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
                children: state.badges
                    .map(
                      (badge) => Chip(
                        avatar: const Icon(Icons.workspace_premium_outlined,
                            size: 14),
                        label: Text(
                          badge,
                          style: const TextStyle(fontSize: 10),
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
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 9,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final VoidCallback onEdit;
  final VoidCallback onExport;
  final VoidCallback onDeleteData;
  final VoidCallback onAbout;

  const _SettingsCard({
    required this.onEdit,
    required this.onExport,
    required this.onDeleteData,
    required this.onAbout,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit Profil'),
            subtitle: const Text('Ubah data tubuh dan target'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onEdit,
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: const Text('Lihat Ringkasan Data'),
            subtitle: const Text('Pratinjau data pribadi'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onExport,
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Hapus Data Lokal'),
            subtitle: const Text('Bersihkan catatan harian'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onDeleteData,
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Tentang PureFit'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onAbout,
          ),
        ],
      ),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  final UserProfile profile;
  final ValueChanged<UserProfile> onSave;

  const _EditProfileSheet({required this.profile, required this.onSave});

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
        TextEditingController(text: profile.currentWeightKg.toStringAsFixed(1));
    _targetController = TextEditingController(
      text: profile.targetWeightKg.toStringAsFixed(1),
    );
    _weeksController = TextEditingController(text: '${profile.targetWeeks}');
    _gender = profile.gender;
    _activityLevel = profile.activityLevel;
    _goalType = profile.goalType;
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

  void _submit() {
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
    if (age < 10 || age > 100) {
      setState(() => _error = 'Usia harus antara 10 dan 100 tahun.');
      return;
    }
    if (height < 100 || height > 250) {
      setState(() => _error = 'Tinggi harus antara 100 dan 250 cm.');
      return;
    }
    if (weight < 30 || weight > 300 || target < 30 || target > 300) {
      setState(() => _error = 'Berat harus antara 30 dan 300 kg.');
      return;
    }
    if (weeks < 2 || weeks > 52) {
      setState(() => _error = 'Target waktu harus antara 2 dan 52 minggu.');
      return;
    }

    widget.onSave(
      widget.profile.copyWith(
        name: name,
        age: age,
        gender: _gender,
        heightCm: height,
        currentWeightKg: weight,
        activityLevel: _activityLevel,
        goalType: _goalType,
        targetWeightKg: target,
        targetWeeks: weeks,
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
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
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
