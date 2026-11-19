import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/widgets/progress_ring.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/onboarding/domain/onboarding_options.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';

enum _Step { welcome, name, gender, age, body, goal, target, activity, preferences, summary }

/// Onboarding quiz: mengumpulkan data tubuh & tujuan, lalu menghitung
/// BMI, BMR, TDEE, target kalori, dan makro.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _nameController = TextEditingController();
  int _index = 0;
  bool _forward = true;
  bool _consent = false;
  String? _gender;
  int _age = 25;
  double _height = 160;
  double _weight = 60;
  String? _goal;
  double _targetWeight = 60;
  int _targetWeeks = 12;
  String? _activity;
  final Set<String> _preferences = {};
  final Set<String> _allergies = {};
  final Set<String> _conditions = {};
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authUserProvider).valueOrNull;
    final existing = ref.read(remoteProfileProvider).valueOrNull?.profile;
    final name = existing?.name ?? user?.displayName ?? '';
    _nameController.text = name == UserProfile.initial.name ? '' : name;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  List<_Step> get _steps => [
        _Step.welcome,
        _Step.name,
        _Step.gender,
        _Step.age,
        _Step.body,
        _Step.goal,
        if (_goal != null && _goal != 'maintain') _Step.target,
        _Step.activity,
        _Step.preferences,
        _Step.summary,
      ];

  _Step get _step => _steps[_index.clamp(0, _steps.length - 1)];

  UserProfile get _profile => UserProfile(
        name: _nameController.text.trim().isEmpty
            ? 'Sahabat PureFit'
            : _nameController.text.trim(),
        age: _age,
        gender: _gender ?? 'female',
        heightCm: _height,
        currentWeightKg: _weight,
        activityLevel: _activity ?? 'lightly_active',
        goalType: _goal ?? 'maintain',
        targetWeightKg: _goal == 'maintain' ? _weight : _targetWeight,
        targetWeeks: _goal == 'maintain' ? 12 : _targetWeeks,
        dietPreferences: _preferences.toList(),
        allergies: _allergies.toList(),
        healthConditions: _conditions.toList(),
      );

  double get _weeklyChange =>
      (_weight - _targetWeight).abs() / (_targetWeeks <= 0 ? 1 : _targetWeeks);

  bool get _canContinue {
    switch (_step) {
      case _Step.welcome:
        return _consent;
      case _Step.name:
        final length = _nameController.text.trim().length;
        return length >= 2 && length <= 40;
      case _Step.gender:
        return _gender != null;
      case _Step.goal:
        return _goal != null;
      case _Step.target:
        final aboveMinimum = _goal != 'weight_loss' ||
            _targetWeight >= OnboardingRules.minTargetWeight(_height);
        return aboveMinimum &&
            _weeklyChange <= OnboardingRules.maxWeeklyChange &&
            (_targetWeight - _weight).abs() >= 0.5;
      case _Step.activity:
        return _activity != null;
      case _Step.age:
      case _Step.body:
      case _Step.preferences:
      case _Step.summary:
        return true;
    }
  }

  void _next() {
    FocusScope.of(context).unfocus();
    if (!_canContinue) return;
    if (_step == _Step.summary) {
      _finish();
      return;
    }
    // Berat bisa berubah setelah tujuan dipilih: hitung ulang target default.
    if (_step == _Step.body && _goal != null) _selectGoal(_goal!);
    setState(() {
      _forward = true;
      _index = (_index + 1).clamp(0, _steps.length - 1);
    });
  }

  void _back() {
    FocusScope.of(context).unfocus();
    if (_index == 0) return;
    setState(() {
      _forward = false;
      _index--;
    });
  }

  void _selectGoal(String goal) {
    setState(() {
      _goal = goal;
      final minTarget = OnboardingRules.minTargetWeight(_height);
      if (goal == 'weight_loss') {
        final upper = _weight - 0.5;
        _targetWeight =
            minTarget >= upper ? upper : (_weight - 5).clamp(minTarget, upper);
      } else if (goal == 'weight_gain') {
        _targetWeight = _weight + 4 > 200 ? 200 : _weight + 4;
      } else {
        _targetWeight = _weight;
      }
      _targetWeeks = OnboardingRules.minimumWeeks(_weight, _targetWeight)
          .clamp(8, 104);
    });
  }

  Future<void> _finish() async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final profile = _profile;
    try {
      await ref
          .read(profileRepositoryProvider)
          .save(userId, profile, completeOnboarding: true);
      ref.read(userProfileProvider.notifier).updateProfile(profile);
      await ref.read(weightProvider.notifier).addEntry(profile.currentWeightKg);
      ref.invalidate(remoteProfileProvider);
    } catch (error) {
      if (mounted) {
        setState(() => _error =
            'Profil belum tersimpan. Periksa koneksi internetmu lalu coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final steps = _steps;
    final progress = (_index + 1) / steps.length;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 48,
                    child: _index > 0
                        ? IconButton(
                            onPressed: _back,
                            tooltip: 'Kembali',
                            icon: const Icon(Icons.arrow_back_rounded),
                          )
                        : null,
                  ),
                  Expanded(child: SoftProgressBar(value: progress, color: scheme.primary)),
                  const SizedBox(width: 12),
                  Text(
                    '${_index + 1}/${steps.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (_index == 0)
                    TextButton(
                      onPressed: () => ref.read(authRepositoryProvider).signOut(),
                      child: const Text('Keluar'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [...previous, ?current],
                ),
                transitionBuilder: (child, animation) {
                  final incoming = child.key == ValueKey(_step);
                  final dx = (_forward == incoming) ? 0.12 : -0.12;
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween(begin: Offset(dx, 0), end: Offset.zero)
                          .animate(animation),
                      child: child,
                    ),
                  );
                },
                child: KeyedSubtree(
                  key: ValueKey(_step),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    child: _buildStep(context),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Column(
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.error, fontSize: 13),
                      ),
                    ),
                  LoadingButton(
                    label: _step == _Step.summary
                        ? 'Mulai Perjalananku'
                        : _step == _Step.preferences &&
                                _preferences.isEmpty &&
                                _allergies.isEmpty &&
                                _conditions.isEmpty
                            ? 'Lewati'
                            : 'Lanjut',
                    icon: _step == _Step.summary ? Icons.rocket_launch_rounded : null,
                    loading: _saving,
                    onPressed: _canContinue ? _next : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep(BuildContext context) {
    switch (_step) {
      case _Step.welcome:
        return _WelcomeStep(
          consent: _consent,
          onConsentChanged: (value) => setState(() => _consent = value),
        );
      case _Step.name:
        return _StepFrame(
          title: 'Siapa nama panggilanmu?',
          subtitle: 'Biar Coach PureFit bisa menyapamu dengan akrab.',
          child: TextField(
            controller: _nameController,
            autofocus: true,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            style: Theme.of(context).textTheme.titleLarge,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _next(),
            decoration: const InputDecoration(
              hintText: 'Contoh: Rina',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
          ),
        );
      case _Step.gender:
        return _StepFrame(
          title: 'Jenis kelamin',
          subtitle: 'Dipakai untuk rumus metabolisme basal (Mifflin-St Jeor).',
          child: Row(
            children: [
              Expanded(
                child: _ChoiceCard(
                  icon: Icons.male_rounded,
                  label: 'Laki-laki',
                  selected: _gender == 'male',
                  onTap: () => setState(() => _gender = 'male'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ChoiceCard(
                  icon: Icons.female_rounded,
                  label: 'Perempuan',
                  selected: _gender == 'female',
                  onTap: () => setState(() => _gender = 'female'),
                ),
              ),
            ],
          ),
        );
      case _Step.age:
        return _StepFrame(
          title: 'Berapa usiamu?',
          subtitle: 'Kebutuhan energi berubah seiring usia.',
          child: Column(
            children: [
              _ValueStepper(
                value: '$_age',
                unit: 'tahun',
                onMinus: _age > 13 ? () => setState(() => _age--) : null,
                onPlus: _age < 80 ? () => setState(() => _age++) : null,
              ),
              Slider(
                value: _age.toDouble(),
                min: 13,
                max: 80,
                divisions: 67,
                label: '$_age',
                onChanged: (value) => setState(() => _age = value.round()),
              ),
              if (_age < 18)
                const _InfoNote(
                  icon: Icons.family_restroom_rounded,
                  text:
                      'Untuk usia di bawah 18 tahun, target kalori sebaiknya didampingi orang tua atau tenaga kesehatan karena tubuh masih bertumbuh.',
                ),
            ],
          ),
        );
      case _Step.body:
        return _StepFrame(
          title: 'Tinggi & berat badan',
          subtitle: 'Perkiraan juga tidak apa-apa. Kamu bisa mengubahnya kapan saja.',
          child: Column(
            children: [
              _MeasureCard(
                label: 'Tinggi badan',
                icon: Icons.height_rounded,
                value: _height,
                unit: 'cm',
                min: 120,
                max: 220,
                step: 1,
                onChanged: (value) => setState(() => _height = value),
              ),
              const SizedBox(height: 12),
              _MeasureCard(
                label: 'Berat badan',
                icon: Icons.monitor_weight_outlined,
                value: _weight,
                unit: 'kg',
                min: 30,
                max: 200,
                step: 0.5,
                onChanged: (value) => setState(() => _weight = value),
              ),
              const SizedBox(height: 12),
              _BmiChip(profile: _profile),
            ],
          ),
        );
      case _Step.goal:
        return _StepFrame(
          title: 'Apa tujuan utamamu?',
          subtitle: 'Semua tujuan sama baiknya. Pilih yang paling sesuai saat ini.',
          child: Column(
            children: [
              for (final option in OnboardingOptions.goals)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _OptionTile(
                    option: option,
                    selected: _goal == option.value,
                    onTap: () => _selectGoal(option.value),
                  ),
                ),
            ],
          ),
        );
      case _Step.target:
        return _TargetStep(
          isLoss: _goal == 'weight_loss',
          height: _height,
          currentWeight: _weight,
          targetWeight: _targetWeight,
          weeks: _targetWeeks,
          onTargetChanged: (value) => setState(() => _targetWeight = value),
          onWeeksChanged: (value) => setState(() => _targetWeeks = value),
          onAutoAdjust: () => setState(() => _targetWeeks =
              OnboardingRules.minimumWeeks(_weight, _targetWeight)),
        );
      case _Step.activity:
        return _StepFrame(
          title: 'Seberapa aktif keseharianmu?',
          subtitle: 'Termasuk pekerjaan dan olahraga rutin.',
          child: Column(
            children: [
              for (final option in OnboardingOptions.activities)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _OptionTile(
                    option: option,
                    selected: _activity == option.value,
                    onTap: () => setState(() => _activity = option.value),
                  ),
                ),
            ],
          ),
        );
      case _Step.preferences:
        return _StepFrame(
          title: 'Preferensi & kondisi khusus',
          subtitle: 'Opsional. Membantu rekomendasi menu dan AI Coach lebih relevan.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ChipGroup(
                title: 'Preferensi makanan',
                options: OnboardingOptions.dietPreferences,
                selected: _preferences,
                onToggle: (value) => setState(() => _toggle(_preferences, value)),
              ),
              _ChipGroup(
                title: 'Alergi / pantangan',
                options: OnboardingOptions.allergies,
                selected: _allergies,
                onToggle: (value) => setState(() => _toggle(_allergies, value)),
              ),
              _ChipGroup(
                title: 'Kondisi kesehatan',
                options: OnboardingOptions.healthConditions,
                selected: _conditions,
                onToggle: (value) => setState(() => _toggle(_conditions, value)),
              ),
              if (_conditions.isNotEmpty)
                _InfoNote(
                  icon: Icons.medical_information_outlined,
                  text: _conditions.contains('Hamil/menyusui')
                      ? 'Saat hamil atau menyusui, kebutuhan energi meningkat dan defisit kalori umumnya tidak disarankan. Diskusikan target dengan dokter atau bidan ya.'
                      : 'Target dari PureFit bersifat umum. Untuk kondisi ini, diskusikan target kalori dengan dokter atau ahli gizi.',
                ),
            ],
          ),
        );
      case _Step.summary:
        return _SummaryStep(profile: _profile);
    }
  }

  void _toggle(Set<String> set, String value) {
    if (!set.remove(value)) set.add(value);
  }
}

// ───────────────────────────── Langkah-langkah ─────────────────────────────

class _StepFrame extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;

  const _StepFrame({required this.title, required this.subtitle, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        child,
      ],
    );
  }
}

class _WelcomeStep extends StatelessWidget {
  final bool consent;
  final ValueChanged<bool> onConsentChanged;

  const _WelcomeStep({required this.consent, required this.onConsentChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 132,
            height: 132,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.brandGradient,
              boxShadow: [
                BoxShadow(
                  color: AppColors.brand.withValues(alpha: 0.3),
                  blurRadius: 40,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: const Icon(Icons.waving_hand_rounded, color: Colors.white, size: 60),
          ),
        ),
        const SizedBox(height: 28),
        Text('Hai! Yuk kenalan dulu', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(
          'Jawab beberapa pertanyaan singkat (sekitar 1 menit) supaya PureFit bisa menghitung target yang pas untukmu.',
          style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        const _FeatureRow(
          icon: Icons.track_changes_rounded,
          color: AppColors.brand,
          text: 'Target kalori & makro yang personal',
        ),
        const _FeatureRow(
          icon: Icons.auto_awesome_rounded,
          color: AppColors.coach,
          text: 'AI Coach yang memahami tujuanmu',
        ),
        const _FeatureRow(
          icon: Icons.show_chart_rounded,
          color: AppColors.weight,
          text: 'Prediksi progres berat yang realistis',
        ),
        const SizedBox(height: 16),
        Material(
          color: scheme.primary.withValues(alpha: consent ? 0.10 : 0.05),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => onConsentChanged(!consent),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 10, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: consent,
                    onChanged: (value) => onConsentChanged(value ?? false),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        'Saya setuju PureFit memproses data kesehatan saya (seperti berat, tinggi, dan catatan makan) untuk menghitung target dan memberi rekomendasi. Data hanya bisa diakses oleh saya.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FeatureRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _FeatureRow({required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          IconBadge(icon: icon, color: color, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ChoiceCard({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: selected ? scheme.primary.withValues(alpha: 0.10) : scheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1.2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Column(
            children: [
              Icon(icon, size: 48, color: selected ? scheme.primary : scheme.onSurfaceVariant),
              const SizedBox(height: 10),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: selected ? scheme.primary : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final OnboardingOption option;
  final bool selected;
  final VoidCallback onTap;

  const _OptionTile({required this.option, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: selected ? scheme.primary.withValues(alpha: 0.08) : scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1.2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              IconBadge(
                icon: option.icon,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
                size: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(option.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    if (option.description != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        option.description!,
                        style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: selected ? 1 : 0,
                child: Icon(Icons.check_circle_rounded, color: scheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ValueStepper extends StatelessWidget {
  final String value;
  final String unit;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  const _ValueStepper({
    required this.value,
    required this.unit,
    required this.onMinus,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton.filledTonal(
          onPressed: onMinus,
          iconSize: 26,
          icon: const Icon(Icons.remove_rounded),
          tooltip: 'Kurangi',
        ),
        const SizedBox(width: 18),
        Column(
          children: [
            Text(
              value,
              style: theme.textTheme.displaySmall?.copyWith(
                color: theme.colorScheme.primary,
                fontSize: 52,
              ),
            ),
            Text(unit, style: theme.textTheme.bodySmall),
          ],
        ),
        const SizedBox(width: 18),
        IconButton.filledTonal(
          onPressed: onPlus,
          iconSize: 26,
          icon: const Icon(Icons.add_rounded),
          tooltip: 'Tambah',
        ),
      ],
    );
  }
}

class _MeasureCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final double value;
  final String unit;
  final double min;
  final double max;
  final double step;
  final ValueChanged<double> onChanged;

  const _MeasureCard({
    required this.label,
    required this.icon,
    required this.value,
    required this.unit,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
  });

  String get _formatted =>
      step < 1 ? value.toStringAsFixed(1) : value.toStringAsFixed(0);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
        child: Column(
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(label, style: theme.textTheme.titleSmall)),
                IconButton(
                  onPressed: value - step >= min ? () => onChanged(value - step) : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                  tooltip: 'Kurangi',
                ),
                SizedBox(
                  width: 84,
                  child: Text.rich(
                    TextSpan(
                      text: _formatted,
                      style: theme.textTheme.titleLarge?.copyWith(color: scheme.primary),
                      children: [
                        TextSpan(
                          text: ' $unit',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                IconButton(
                  onPressed: value + step <= max ? () => onChanged(value + step) : null,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  tooltip: 'Tambah',
                ),
              ],
            ),
            Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: ((max - min) / step).round(),
              onChanged: (v) => onChanged((v / step).round() * step),
            ),
          ],
        ),
      ),
    );
  }
}

class _BmiChip extends StatelessWidget {
  final UserProfile profile;

  const _BmiChip({required this.profile});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.insights_rounded, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'BMI ${profile.bmi.toStringAsFixed(1)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  TextSpan(text: ' · ${profile.bmiCategory}'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TargetStep extends StatelessWidget {
  final bool isLoss;
  final double height;
  final double currentWeight;
  final double targetWeight;
  final int weeks;
  final ValueChanged<double> onTargetChanged;
  final ValueChanged<int> onWeeksChanged;
  final VoidCallback onAutoAdjust;

  const _TargetStep({
    required this.isLoss,
    required this.height,
    required this.currentWeight,
    required this.targetWeight,
    required this.weeks,
    required this.onTargetChanged,
    required this.onWeeksChanged,
    required this.onAutoAdjust,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final minTarget = OnboardingRules.minTargetWeight(height);
    final double upper = isLoss
        ? currentWeight - 0.5
        : (currentWeight + 30 > 200 ? 200.0 : currentWeight + 30);
    final double lower = isLoss
        ? (minTarget >= upper
            ? upper
            : (currentWeight - 40).clamp(minTarget, upper).toDouble())
        : currentWeight + 0.5;
    final canPick = upper > lower;
    final target = targetWeight.clamp(lower, upper);
    final diff = (currentWeight - target).abs();
    final pace = diff / weeks;
    final meter = height / 100;
    final targetBmi = target / (meter * meter);

    final (String paceLabel, Color paceColor) = pace <= 0.5
        ? ('Santai & berkelanjutan', AppColors.brand)
        : pace <= OnboardingRules.maxWeeklyChange
            ? ('Cukup menantang', AppColors.carbs)
            : ('Terlalu cepat', scheme.error);

    return _StepFrame(
      title: isLoss ? 'Target berat yang ingin dicapai' : 'Target kenaikan berat',
      subtitle: 'Perubahan bertahap lebih mudah dipertahankan dalam jangka panjang.',
      child: Column(
        children: [
          if (!canPick)
            const _InfoNote(
              icon: Icons.info_outline_rounded,
              text:
                  'Beratmu saat ini sudah berada di batas bawah yang kami rekomendasikan. Pertimbangkan tujuan "Jaga berat" atau diskusikan dengan tenaga kesehatan.',
            )
          else ...[
            _MeasureCard(
              label: 'Target berat',
              icon: Icons.flag_rounded,
              value: target,
              unit: 'kg',
              min: lower,
              max: upper,
              step: 0.5,
              onChanged: onTargetChanged,
            ),
            const SizedBox(height: 12),
            _MeasureCard(
              label: 'Dalam waktu',
              icon: Icons.calendar_month_rounded,
              value: weeks.toDouble(),
              unit: 'mgg',
              min: 4,
              max: 104,
              step: 1,
              onChanged: (value) => onWeeksChanged(value.round()),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: paceColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.speed_rounded, color: paceColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${pace.toStringAsFixed(2)} kg/minggu · $paceLabel',
                          style: TextStyle(fontWeight: FontWeight.w800, color: paceColor),
                        ),
                      ),
                    ],
                  ),
                  if (pace > OnboardingRules.maxWeeklyChange) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Demi keamanan, PureFit membatasi laju maksimal 1 kg per minggu. Tambah durasinya ya.',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurface),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      onPressed: onAutoAdjust,
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                      label: const Text('Atur durasi otomatis'),
                    ),
                  ],
                ],
              ),
            ),
            if (isLoss && targetBmi < 18.5) ...[
              const SizedBox(height: 12),
              const _InfoNote(
                icon: Icons.health_and_safety_outlined,
                text:
                    'Target ini berada di bawah rentang BMI umum (18,5). Pertimbangkan berdiskusi dengan tenaga kesehatan sebelum mengejarnya.',
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ChipGroup extends StatelessWidget {
  final String title;
  final List<String> options;
  final Set<String> selected;
  final ValueChanged<String> onToggle;

  const _ChipGroup({
    required this.title,
    required this.options,
    required this.selected,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in options)
                FilterChip(
                  label: Text(option),
                  selected: selected.contains(option),
                  onSelected: (_) => onToggle(option),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoNote extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoNote({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.carbs.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: const Color(0xFFB7791F)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12.5, height: 1.4, color: scheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryStep extends StatelessWidget {
  final UserProfile profile;

  const _SummaryStep({required this.profile});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final macros = profile.macroTargets;
    final rawTarget = profile.goalType == 'weight_loss'
        ? profile.tdee - 500
        : profile.goalType == 'weight_gain'
            ? profile.tdee + 500
            : profile.tdee;
    final clamped = rawTarget < profile.minimumCalories;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Rencanamu siap, ${profile.name}!', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text(
          'Ini titik awal yang aman. PureFit akan membantumu menyesuaikan seiring waktu.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: AppColors.brandGradient,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            children: [
              ProgressRing(
                progress: 1,
                size: 116,
                strokeWidth: 10,
                color: Colors.white,
                trackColor: Colors.white24,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatThousands(profile.dailyCalorieTarget),
                      style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white),
                    ),
                    const Text('kkal/hari', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Target kalori harian',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      profile.goalLabel,
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    if (profile.goalType != 'maintain') ...[
                      const SizedBox(height: 4),
                      Text(
                        'Menuju ${profile.targetWeightKg.toStringAsFixed(1)} kg dalam ±${profile.targetWeeks} minggu',
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            _MacroSummary(label: 'Protein', grams: macros['protein'] ?? 0, color: AppColors.protein),
            const SizedBox(width: 10),
            _MacroSummary(label: 'Karbo', grams: macros['carbs'] ?? 0, color: AppColors.carbs),
            const SizedBox(width: 10),
            _MacroSummary(label: 'Lemak', grams: macros['fat'] ?? 0, color: AppColors.fat),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                _SummaryRow(
                  label: 'BMI',
                  value: '${profile.bmi.toStringAsFixed(1)} · ${profile.bmiCategory}',
                ),
                _SummaryRow(label: 'BMR (energi saat istirahat)', value: '${formatThousands(profile.bmr)} kkal'),
                _SummaryRow(label: 'TDEE (total energi harian)', value: '${formatThousands(profile.tdee)} kkal'),
                _SummaryRow(label: 'Level aktivitas', value: profile.activityLabel),
              ],
            ),
          ),
        ),
        if (clamped) ...[
          const SizedBox(height: 4),
          _InfoNote(
            icon: Icons.shield_outlined,
            text:
                'Target disesuaikan ke batas minimum aman ${formatThousands(profile.minimumCalories)} kkal/hari. Untuk target lebih rendah, diperlukan pengawasan tenaga medis.',
          ),
        ],
      ],
    );
  }
}

class _MacroSummary extends StatelessWidget {
  final String label;
  final int grams;
  final Color color;

  const _MacroSummary({required this.label, required this.grams, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$grams g',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(label, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
