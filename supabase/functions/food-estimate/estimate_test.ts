import { test } from "node:test";
import assert from "node:assert/strict";
import { checkEstimate, estimateUserText } from "./estimate.ts";

const seblak = {
  recognized: true,
  name: "Seblak",
  portion_label: "1 mangkuk",
  grams: 300,
  calories: 420,
  protein_g: 12.34,
  carbs_g: 55,
  fat_g: 17,
};

test("jawaban wajar diterima dan dibulatkan", () => {
  const e = checkEstimate(seblak, "seblak", null);
  assert.deepEqual(e, {
    name: "Seblak",
    portion_label: "1 mangkuk",
    grams: 300,
    calories: 420,
    protein: 12.3,
    carbs: 55,
    fat: 17,
  });
});

test("gram dari user menang atas gram dari model", () => {
  assert.equal(checkEstimate(seblak, "seblak", 200)?.grams, 200);
});

test("bukan makanan, angka mustahil, atau makro tidak cocok ditolak", () => {
  assert.equal(checkEstimate({ ...seblak, recognized: false }, "x", null), null);
  assert.equal(checkEstimate({ ...seblak, calories: 9000 }, "x", null), null);
  assert.equal(checkEstimate({ ...seblak, grams: 10 }, "x", null), null); // 4200 kkal/100 g
  assert.equal(checkEstimate({ ...seblak, protein_g: 0, carbs_g: 0, fat_g: 0 }, "x", null), null);
  assert.equal(checkEstimate({ ...seblak, fat_g: -1 }, "x", null), null);
  assert.equal(checkEstimate("bukan objek", "x", null), null);
});

test("minuman nol kalori tetap boleh", () => {
  const air = { ...seblak, name: "Teh tawar", grams: 250, calories: 2, protein_g: 0, carbs_g: 0.5, fat_g: 0 };
  assert.equal(checkEstimate(air, "teh tawar", null)?.calories, 2);
});

test("nama kosong dari model memakai nama dari user", () => {
  assert.equal(checkEstimate({ ...seblak, name: " " }, "seblak", null)?.name, "seblak");
});

test("teks ke model memuat nama dan porsi", () => {
  assert.equal(estimateUserText("seblak", 250.4), "Makanan: seblak\nPorsi: 250 g");
  assert.equal(estimateUserText("seblak", null), "Makanan: seblak\nPorsi: porsi umum");
});
