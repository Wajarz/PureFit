import 'dart:math';

/// Pembangkit acak xorshift32 yang hasilnya sama persis dengan versi
/// TypeScript (`supabase/functions/_shared/engine/random.ts`). Dipakai agar
/// meal plan dengan seed yang sama identik di HP dan di server.
class SeededRandom implements Random {
  static const _mask = 0xFFFFFFFF;
  int _state;

  SeededRandom(int seed) : _state = _initialState(seed);

  static int _initialState(int seed) {
    final mixed = (seed ^ 0x9E3779B9) & _mask;
    return mixed == 0 ? 0x6D2B79F5 : mixed;
  }

  int _next() {
    var x = _state;
    x = (x ^ (x << 13)) & _mask;
    x ^= x >> 17;
    x = (x ^ (x << 5)) & _mask;
    _state = x;
    return x;
  }

  @override
  double nextDouble() => _next() / 4294967296;

  @override
  int nextInt(int max) {
    if (max <= 0) throw RangeError.range(max, 1, null, 'max');
    return (nextDouble() * max).floor();
  }

  @override
  bool nextBool() => nextDouble() < 0.5;
}
