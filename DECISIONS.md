# Overnight decisions log (branch `overnight/claude-tasks`)

Choices made without asking, newest last. Each says what, why, and how to undo.

## 2026-12-04 night

1. **Branch.** Created `overnight/claude-tasks` from `redesign-kunyit` (same commit as `purefit-kunyit`, bec5959) in the existing worktree `.claude/worktrees/cranky-banach-2131b1`. The worktree already held the ML data, the venv and the uncommitted non-food script changes, so a fresh worktree would have meant copying ~20 GB. Your main folder (`purefit-kunyit`) is untouched.
2. **Deny rules.** Wrote your JSON to `.claude/settings.json` in both the main folder and this worktree, plus `Read(**/.env)` and `Read(**/.env.*)` so secrets files cannot be read. `.claude/` stays uncommitted (Handoff rule). Not done, needs you: `/sandbox`, GitHub branch protection on `main`.
3. **No push, no PR.** Your message asks for commits on a feature branch; Handoff.md says no push without your explicit OK, and `gh` is not installed. All commits are local only.
4. **Never committed:** `supabase/config.toml` (modified before tonight), `.claude/`, `graphify-out/`, `supabase/.branches/`, `supabase/.temp/`, `Handoff.md`, ML data/runs/exports (gitignored).
5. **Fine-tune result picked:** `runs/seg-small-nf/checkpoint_best_total.pth` (epoch 3 of 3; val mask mAP 0.365 vs 0.353 for the old model; val now includes non-food photos, so close but not exactly comparable).
6. **int8 vs fp32.** The export script picked fp32 (123 MB) because int8 agreed with fp32 on 94.3% of detections, just under its 95% bar (old model: 95.5%). Evaluating both on the full test set before choosing; see entry 8.
7. **Wrong COCO ids in `fetch_nonfood.py` (TODO 1): fixed for future runs, no retrain.** 33 of the 1,263 negatives (2.6%) contain a sink, oven, microwave or fridge; 21 of them are cats in sinks, which is the very case the negatives target. Their captions passed the food-word filter, so food in them is unlikely. A 3-hour retrain for this is not worth it tonight. The script now asserts the excluded ids by name.
   - Test rule for commits that touch no Dart and no app asset: Python `py_compile` plus the script's own asserts. The Flutter suite result is unchanged from the 00:40 baseline (analyze clean, 80 tests pass) because the Dart tree is identical.
