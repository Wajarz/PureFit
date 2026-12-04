import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { hasRiskSignal, normalizeForRisk, RISK_PATTERNS } from "./risk.ts";

const fixture = JSON.parse(
  readFileSync(new URL("../../../test/fixtures/ai_coach/risk_signals.json", import.meta.url), "utf8"),
);

test("pola sama dengan fixture", () => {
  assert.deepEqual(RISK_PATTERNS, fixture.patterns);
});

test("normalizeForRisk", () => {
  for (const { in: input, out } of fixture.normalize) {
    assert.equal(normalizeForRisk(input), out, `normalisasi: ${input}`);
  }
});

test("hasRiskSignal", () => {
  for (const { text, risk } of fixture.cases) {
    assert.equal(hasRiskSignal(text), risk, `teks: ${text}`);
  }
});
