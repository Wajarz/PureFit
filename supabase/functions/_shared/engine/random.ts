// xorshift32 yang identik dengan SeededRandom di
// lib/features/ai_coach/engine/seeded_random.dart.

export interface RandomSource {
  nextInt(max: number): number;
}

export class SeededRandom implements RandomSource {
  private state: number;

  constructor(seed: number) {
    const mixed = ((seed ^ 0x9E3779B9) >>> 0);
    this.state = mixed === 0 ? 0x6D2B79F5 : mixed;
  }

  private next(): number {
    let x = this.state;
    x = (x ^ (x << 13)) >>> 0;
    x = (x ^ (x >>> 17)) >>> 0;
    x = (x ^ (x << 5)) >>> 0;
    this.state = x;
    return x;
  }

  nextDouble(): number {
    return this.next() / 4294967296;
  }

  nextInt(max: number): number {
    if (max <= 0) throw new RangeError("max harus > 0");
    return Math.floor(this.nextDouble() * max);
  }
}

/** Seed acak untuk produksi. */
export function randomSeed(): number {
  return Math.floor(Math.random() * 0xFFFFFFFF);
}
