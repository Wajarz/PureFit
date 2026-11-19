import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';

class GamificationState {
  final int dailyStreak;
  final int totalStreak;
  final int badgesEarned;
  final DateTime? lastCheckIn;
  final List<String> badges;

  const GamificationState({
    this.dailyStreak = 0,
    this.totalStreak = 0,
    this.badgesEarned = 0,
    this.lastCheckIn,
    this.badges = const [],
  });

  bool get checkedInToday {
    final last = lastCheckIn;
    if (last == null) return false;
    final now = DateTime.now();
    return last.year == now.year &&
        last.month == now.month &&
        last.day == now.day;
  }

  GamificationState copyWith({
    int? dailyStreak,
    int? totalStreak,
    int? badgesEarned,
    DateTime? lastCheckIn,
    List<String>? badges,
  }) {
    return GamificationState(
      dailyStreak: dailyStreak ?? this.dailyStreak,
      totalStreak: totalStreak ?? this.totalStreak,
      badgesEarned: badgesEarned ?? this.badgesEarned,
      lastCheckIn: lastCheckIn ?? this.lastCheckIn,
      badges: badges ?? this.badges,
    );
  }
}

class GamificationNotifier extends StateNotifier<GamificationState> {
  GamificationNotifier() : super(const GamificationState());

  /// Check-in harian. Hanya bisa sekali per hari.
  bool checkIn() {
    final now = DateTime.now();
    final last = state.lastCheckIn;
    if (last != null) {
      final lastDate = DateTime(last.year, last.month, last.day);
      final nowDate = DateTime(now.year, now.month, now.day);
      if (lastDate == nowDate) return false;
    }

    var newDaily = 1;
    if (last != null) {
      final lastDate = DateTime(last.year, last.month, last.day);
      final nowDate = DateTime(now.year, now.month, now.day);
      if (nowDate.difference(lastDate).inDays == 1) {
        newDaily = state.dailyStreak + 1;
      }
    }

    final newTotal = newDaily > state.totalStreak ? newDaily : state.totalStreak;
    final badges = [...state.badges];
    if (!badges.contains('Langkah Pertama')) {
      badges.add('Langkah Pertama');
    }
    if (newDaily >= 3 && !badges.contains('Konsisten 3 Hari')) {
      badges.add('Konsisten 3 Hari');
    }
    if (newDaily >= 7 && !badges.contains('Seminggu Hebat')) {
      badges.add('Seminggu Hebat');
    }
    if (newDaily >= 30 && !badges.contains('Konsisten 30 Hari')) {
      badges.add('Konsisten 30 Hari');
    }

    state = GamificationState(
      dailyStreak: newDaily,
      totalStreak: newTotal,
      badgesEarned: badges.length,
      lastCheckIn: now,
      badges: badges,
    );
    return true;
  }

  void logActivity() {
    checkIn();
  }
}

final gamificationProvider =
    StateNotifierProvider<GamificationNotifier, GamificationState>((ref) {
  // Streak & badge masih di memori: jangan terbawa ke user/sesi berikutnya.
  ref.watch(currentUserIdProvider);
  return GamificationNotifier();
});
