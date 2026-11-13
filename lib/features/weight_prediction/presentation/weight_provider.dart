import 'package:flutter_riverpod/flutter_riverpod.dart';

class WeightEntry {
  final String id;
  final double weightKg;
  final DateTime date;

  const WeightEntry({
    required this.id,
    required this.weightKg,
    required this.date,
  });
}

class WeightState {
  final List<WeightEntry> entries;

  const WeightState({this.entries = const []});

  WeightEntry? get latest => entries.isEmpty ? null : entries.last;
  WeightEntry? get previous =>
      entries.length < 2 ? null : entries[entries.length - 2];
  double? get currentWeight => latest?.weightKg;

  WeightState copyWith({List<WeightEntry>? entries}) {
    return WeightState(entries: entries ?? this.entries);
  }
}

class WeightNotifier extends StateNotifier<WeightState> {
  WeightNotifier() : super(const WeightState());

  void addEntry(double weightKg, {DateTime? date}) {
    final now = date ?? DateTime.now();
    final entry = WeightEntry(
      id: now.microsecondsSinceEpoch.toString(),
      weightKg: weightKg,
      date: now,
    );
    final updated = [...state.entries, entry]
      ..sort((a, b) => a.date.compareTo(b.date));
    state = WeightState(entries: updated);
  }

  void removeEntry(String id) {
    state = WeightState(
      entries: state.entries.where((entry) => entry.id != id).toList(),
    );
  }

  void clear() {
    state = const WeightState();
  }
}

final weightProvider =
    StateNotifierProvider<WeightNotifier, WeightState>((ref) {
  return WeightNotifier();
});
