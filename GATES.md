# Gates: Styxborn — Motion & Look Cook (Godot 4.7.2)

Scope: Upgrade STYXBORN past the R4–R8 static-still plateau with true multi-frame fluid animation & secondary motion, Sakurai + Hades combat kinesthetics & responsiveness, normal-mapped dynamic 2D lighting & look development, and locked >= 120 FPS (1% low >= 120 FPS, 0 hitches) verified via 60 fps motion strips, 60s real-input gameplay clips, and blind 3-family critics >= 9.0/10 on all 6 Motion & Look axes without adding new rooms, gods, boons, UI screens, or modes.

- [ ] G0: gate ledger passes strict structural and semantic lint
  CHECK: node C:/Users/OG/.agents/skills/unlazy/scripts/gate-lint.mjs GATES.md
  EXPECT: LINT OK
  EVIDENCE: pending

- [ ] G1: Godot 4.7.2 project hygiene, static-typed GDScript 2.0, .uid integrity, and zero Godot 3 syntax hold across all scripts
  CHECK: node scripts/verify_hygiene.mjs
  EXPECT: HYGIENE_VERIFIED
  EVIDENCE: pending

- [ ] G2: repeatable check.ps1 passes headless import, check-only, compile scan, all unit tests, and 180-frame soak with zero SCRIPT ERROR or ERROR lines
  CHECK: powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1
  EXPECT: CHECK_PS1_ALL_PASSED
  EVIDENCE: pending

- [ ] G3: pure combat math and roguelike unit tests cover damage, crit, backstab, wall-slam, status procs, boon stacking, 4 rarities, Pom scaling, 4 Duo boons, and chamber pools
  CHECK: node scripts/verify_content_and_tests.mjs
  EXPECT: CONTENT_AND_TESTS_VERIFIED
  EVIDENCE: pending

- [ ] G4: fluid multi-frame animation cycles, zero duplicate static sprite files, Verlet secondary cloth/cape motion, foot-grounded shadows, hit-flash z-boost above VFX, and smooth non-popping state transitions verified in live simulation
  CHECK: node scripts/verify_animation_fluidity.mjs
  EXPECT: ANIMATION_FLUIDITY_VERIFIED
  EVIDENCE: pending

- [ ] G5: Sakurai + Hades game feel, <= 1 frame input-to-photon latency on deterministic fixed timestep, corner correction, 120 ms input buffer, full animation cancels, tiered hitstop + impact frames, directional trauma shake, painted floor telegraphs, audio priority/adaptive intensity, and controller haptics verified in live simulation
  CHECK: node scripts/verify_combat_feel.mjs
  EXPECT: COMBAT_FEEL_VERIFIED
  EVIDENCE: pending

- [ ] G6: look development with CanvasTexture normal maps, dynamic PointLight2D braziers & combat bounce lights, contact AO, animated Styx/lava caustics, volumetric light shafts, persistent anti-tiled combat decals, ACES/AgX HDR tonemapping, biome grading, blue-noise dithering, and complete shader prewarm verified
  CHECK: node scripts/verify_look_dev.mjs
  EXPECT: LOOK_DEV_VERIFIED
  EVIDENCE: pending

- [ ] G7: existing roguelike loop (5+ Olympian gods, 35+ Boons, 4+ Duos, 8+ chambers, 6+ enemies, 2-phase Boss, atomic Mirror save) remains intact with zero regressions
  CHECK: node scripts/verify_roguelike_loop.mjs
  EXPECT: ROGUELIKE_LOOP_VERIFIED
  EVIDENCE: pending

- [ ] G8: real-GPU Motion & Look Cook capture runs on RTX 2080 Ti producing 1080p S01–S10 stills, side-by-side Hades plates, A/B vs R08 plates, 4 frame-by-frame 60 fps action strips, 60-second 60 fps real-input gameplay MP4, and telemetry JSON
  CHECK: node scripts/verify_gpu_captures.mjs
  EXPECT: GPU_CAPTURES_VERIFIED
  EVIDENCE: pending

- [ ] G9: real-GPU 120 FPS frame pacing holds under heavy combat (avg >= 120 FPS, 1% low >= 120 FPS, p99 <= 8.33 ms, 0 post-warmup shader-compile hitches, 0 runtime errors)
  CHECK: node scripts/verify_perf_budget.mjs
  EXPECT: PERF_BUDGET_VERIFIED
  EVIDENCE: pending

- [ ] G10: blind cross-family Cook critics (Opus 5.5 + Astra + Fresh Neon) score >= 9.0/10 median on all 6 Motion & Look axes judged from Hades comparisons, 60 fps motion strips, and 60s gameplay clip
  CHECK: node scripts/verify_cook_scores.mjs
  EXPECT: COOK_SCORES_VERIFIED
  EVIDENCE: pending

- [ ] G11: playable Windows export build succeeds via Godot 4.7.2 export preset and passes smoke verification with zero SCRIPT ERROR or ERROR lines
  CHECK: node scripts/verify_export.mjs
  EXPECT: EXPORT_VERIFIED
  EVIDENCE: pending
