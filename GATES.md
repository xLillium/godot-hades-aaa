# Gates: Styxborn (Godot 4.7.2 Hades-Inspired Action Roguelike)

Scope: Build a complete, original, AAA-quality Hades-inspired isometric action roguelike in Godot 4.7.2 meeting every stack, combat-feel, boon/roguelike, art/shader, UI/audio, real-GPU Cook >=9.0/10, performance, and export requirement.

- [ ] G0: gate ledger itself passes strict structural and semantic lint
  CHECK: node C:/Users/OG/.agents/skills/unlazy/scripts/gate-lint.mjs GATES.md
  EXPECT: LINT OK
  EVIDENCE: pending

- [ ] G1: Godot 4.7.2 project hygiene, static-typed GDScript 2.0, .uid integrity, and zero Godot 3 syntax
  CHECK: node scripts/verify_hygiene.mjs
  EXPECT: HYGIENE_VERIFIED
  EVIDENCE: pending

- [ ] G2: repeatable check.ps1 passes headless import, check-only, pure combat/roguelike unit tests, and boot/soak with zero SCRIPT ERROR or ERROR lines
  CHECK: powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1
  EXPECT: CHECK_PS1_ALL_PASSED
  EVIDENCE: pending

- [ ] G3: pure combat math and roguelike unit tests cover damage, crit, backstab, wall-slam, status procs, boon stacking, 4 rarities, Pom scaling, 4 Duo boons, and chamber pools
  CHECK: node scripts/verify_content_and_tests.mjs
  EXPECT: CONTENT_AND_TESTS_VERIFIED
  EVIDENCE: pending

- [ ] G4: combat kit, controls, Sakurai feel parameters, 120ms input buffer, attack-cancel into dash, Bloodstone cast, Olympian Call, and wall-slam verified in live simulation
  CHECK: node scripts/verify_combat_kit.mjs
  EXPECT: COMBAT_KIT_VERIFIED
  EVIDENCE: pending

- [ ] G5: 5+ distinct Olympian gods, 35+ .tres Boon resources, 4+ Duo boons, 8+ handcrafted chambers, 6+ enemy archetypes, 2-phase Area Boss, and atomic user:// Mirror save loop verified
  CHECK: node scripts/verify_roguelike_loop.mjs
  EXPECT: ROGUELIKE_LOOP_VERIFIED
  EVIDENCE: pending

- [ ] G6: HD painterly art assets, portraits, isometric floor/pillar/prop kits, heraldic boon icons, custom CanvasItem shaders, and layered music/SFX assets exist and load cleanly
  CHECK: node scripts/verify_art_and_audio.mjs
  EXPECT: ART_AND_AUDIO_VERIFIED
  EVIDENCE: pending

- [ ] G7: real-GPU capture and benchmark harness runs on NVIDIA RTX 2080 Ti capturing 1080p stills across all key states, 30-60s gameplay MP4 clip, and GPU telemetry JSON
  CHECK: node scripts/verify_gpu_captures.mjs
  EXPECT: GPU_CAPTURES_VERIFIED
  EVIDENCE: pending

- [ ] G8: real-GPU performance budgets met (avg >= 120 FPS at 1080p, p99 frame time <= 11.0ms, zero shader-compile hitches after warm-up, zero runtime errors)
  CHECK: node scripts/verify_perf_budget.mjs
  EXPECT: PERF_BUDGET_VERIFIED
  EVIDENCE: pending

- [ ] G9: blind cross-family Cook critics score >= 9.0/10 median on all 6 axes against references/hades/ with zero regressions
  CHECK: node scripts/verify_cook_scores.mjs
  EXPECT: COOK_SCORES_VERIFIED
  EVIDENCE: pending

- [ ] G10: playable Windows export build succeeds via Godot 4.7.2 export preset and passes smoke verification with zero SCRIPT ERROR or ERROR lines
  CHECK: node scripts/verify_export.mjs
  EXPECT: EXPORT_VERIFIED
  EVIDENCE: pending
