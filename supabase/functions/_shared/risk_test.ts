import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { DIET_RISK_PATTERNS, hasRiskSignal, normalizeForRisk, RISK_PATTERNS, riskKind } from "./risk.ts";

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

test("pola diet sama dengan fixture dan ada di pola utama", () => {
  assert.deepEqual(DIET_RISK_PATTERNS, fixture.diet_patterns);
  for (const p of DIET_RISK_PATTERNS) assert.ok(RISK_PATTERNS.includes(p), p);
});

test("riskKind", () => {
  for (const { text, kind } of fixture.kinds) {
    assert.equal(riskKind(text), kind, `teks: ${text}`);
  }
});
