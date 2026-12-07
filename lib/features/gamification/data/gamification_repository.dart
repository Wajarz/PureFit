import 'package:purefit/features/gamification/domain/gamification.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Check-in, XP, dan badge. XP dan badge hanya ditambah (tidak diubah),
/// keunikan dijaga constraint di database.
abstract class GamificationRepository {
  Future<List<CheckIn>> fetchCheckIns({int days = 400});
  Future<void> insertCheckIn(CheckIn checkIn);
  Future<List<XpEvent>> fetchXpEvents();
  Future<void> insertXpEvent(XpEvent event);
  Future<Map<String, DateTime>> fetchBadges();
  Future<void> insertBadge(String badgeId);
}

class SupabaseGamificationRepository implements GamificationRepository {
  final SupabaseClient _client;
  final String _userId;

  SupabaseGamificationRepository(this._client, this._userId);

  static bool _isDuplicate(Object error) => error is PostgrestException && error.code == '23505';

  @override
  Future<List<CheckIn>> fetchCheckIns({int days = 400}) async {
    final since = DateTime.now().subtract(Duration(days: days));
    final rows = await _client
        .from('check_ins')
        .select('day, mood, sleep')
        .eq('user_id', _userId)
        .gte('day', dayKey(since))
        .order('day', ascending: true)
        .limit(days + 2);
    return [
      for (final row in rows)
        if (parseDayKey(row['day']) case final day?)
          CheckIn(
            day: day,
            mood: ((row['mood'] as num?) ?? 3).round().clamp(1, 5),
            sleep: SleepQuality.byName(row['sleep']),
          ),
    ];
  }

  @override
  Future<void> insertCheckIn(CheckIn checkIn) async {
    try {
      await _client.from('check_ins').insert({
        'user_id': _userId,
        'day': dayKey(checkIn.day),
        'mood': checkIn.mood.clamp(1, 5),
        'sleep': checkIn.sleep?.name,
      });
    } catch (error) {
      // Sudah check-in dari perangkat lain: anggap berhasil.
      if (!_isDuplicate(error)) rethrow;
    }
  }

  @override
  Future<List<XpEvent>> fetchXpEvents() async {
    final rows = await _client
        .from('xp_events')
        .select('day, action')
        .eq('user_id', _userId)
        .order('day', ascending: true)
        .limit(5000);
    return [
      for (final row in rows)
        if ((parseDayKey(row['day']), XpAction.byKey(row['action'])) case (final day?, final action?))
          XpEvent(day, action),
    ];
  }

  @override
  Future<void> insertXpEvent(XpEvent event) async {
    try {
      await _client.from('xp_events').insert({
        'user_id': _userId,
        'day': dayKey(event.day),
        'action': event.action.key,
        'xp': event.xp,
      });
    } catch (error) {
      if (!_isDuplicate(error)) rethrow;
    }
  }

  @override
  Future<Map<String, DateTime>> fetchBadges() async {
    final rows = await _client.from('user_badges').select('badge_id, earned_at').eq('user_id', _userId);
    return {
      for (final row in rows)
        row['badge_id'] as String: DateTime.tryParse(row['earned_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
    };
  }

  @override
  Future<void> insertBadge(String badgeId) async {
    try {
      await _client.from('user_badges').insert({'user_id': _userId, 'badge_id': badgeId});
    } catch (error) {
      if (!_isDuplicate(error)) rethrow;
    }
  }
}

/// Untuk uji.
class InMemoryGamificationRepository implements GamificationRepository {
  final List<CheckIn> checkIns;
  final List<XpEvent> xpEvents;
  final Map<String, DateTime> badges;

  InMemoryGamificationRepository({List<CheckIn>? checkIns, List<XpEvent>? xpEvents, Map<String, DateTime>? badges})
      : checkIns = checkIns ?? [],
        xpEvents = xpEvents ?? [],
        badges = badges ?? {};

  @override
  Future<List<CheckIn>> fetchCheckIns({int days = 400}) async => [...checkIns];

  @override
  Future<void> insertCheckIn(CheckIn checkIn) async {
    if (checkIns.any((c) => c.day == checkIn.day)) return;
    checkIns.add(checkIn);
  }

  @override
  Future<List<XpEvent>> fetchXpEvents() async => [...xpEvents];

  @override
  Future<void> insertXpEvent(XpEvent event) async {
    if (xpEvents.any((e) => e.key == event.key)) return;
    xpEvents.add(event);
  }

  @override
  Future<Map<String, DateTime>> fetchBadges() async => {...badges};

  @override
  Future<void> insertBadge(String badgeId) async => badges.putIfAbsent(badgeId, DateTime.now);
}
