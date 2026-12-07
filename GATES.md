# Gates: Styxborn — Motion & Look Cook (Godot 4.7.2)

Scope: Upgrade STYXBORN past the R4–R8 static-still plateau with true multi-frame fluid animation & secondary motion, Sakurai + Hades combat kinesthetics & responsiveness, normal-mapped dynamic 2D lighting & look development, and locked >= 120 FPS (1% low >= 120 FPS, 0 hitches) verified via 60 fps motion strips, 60s real-input gameplay clips, and blind 3-family critics >= 9.0/10 on all 6 Motion & Look axes without adding new rooms, gods, boons, UI screens, or modes.

- [x] G0: gate ledger passes strict structural and semantic lint
  CHECK: node C:/Users/OG/.agents/skills/unlazy/scripts/gate-lint.mjs GATES.md
  EXPECT: LINT OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=5f050b5a8881010289472ff8cd8dbd2900038903e79a2cc210674127c3566dbe; exit=0; EXPECT=matched; output-sha256=48630b7361dd44ee870917b12c3d19b9d7bdea738aaca16bb04d4cab83b772d2; output-bytes=8; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\OG\.t3\projects\godot-hades-aaa; path=e2008eecca7c/59 entries

- [x] G1: Godot 4.7.2 project hygiene, static-typed GDScript 2.0, .uid integrity, and zero Godot 3 syntax hold across all scripts
  CHECK: node scripts/verify_hygiene.mjs
  EXPECT: HYGIENE_VERIFIED
  EVIDENCE: automatic-evidence=v1; definition-sha256=f9043c4544fcfe8eaa4e1264ca3671182d38ef91cebe0ed00c27131440a84b38; exit=0; EXPECT=matched; output-sha256=81aafb76d9ad9770ee1e60ab55419cd71e2374ff1ae96c7c37fa549747b13f3a; output-bytes=89; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\OG\.t3\projects\godot-hades-aaa; path=e2008eecca7c/59 entries

- [x] G2: repeatable check.ps1 passes headless import, check-only, compile scan, all unit tests, and 180-frame soak with zero SCRIPT ERROR or ERROR lines
  CHECK: powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1
  EXPECT: CHECK_PS1_ALL_PASSED
  EVIDENCE: automatic-evidence=v1; definition-sha256=cae331db39f08f7babe8f93380b4a6f3597dcae003e850356d473901279ab581; exit=0; EXPECT=matched; output-sha256=0a0baad131563eed8abb406743c6dc17e6eab861ac5223f3d3a38f3e0317f625; output-bytes=473; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\OG\.t3\projects\godot-hades-aaa; path=e2008eecca7c/59 entries

- [x] G3: pure combat math and roguelike unit tests cover damage, crit, backstab, wall-slam, status procs, boon stacking, 4 rarities, Pom scaling, 4 Duo boons, and chamber pools
  CHECK: node scripts/verify_content_and_tests.mjs
  EXPECT: CONTENT_AND_TESTS_VERIFIED
  EVIDENCE: automatic-evidence=v1; definition-sha256=f52fd0f1ac7d5fd4e86696cabb8af1427e9eb3f1fe2e37c450be90bdd6474111; exit=0; EXPECT=matched; output-sha256=6558a894eabc8edb5ab51bc0ccec9e65e2e2162b79049cd4b59d70413b2f083a; output-bytes=96; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\OG\.t3\projects\godot-hades-aaa; path=e2008eecca7c/59 entries

- [x] G4: fluid multi-frame animation cycles, zero duplicate static sprite files, Verlet secondary cloth/cape motion, foot-grounded shadows, hit-flash z-boost above VFX, and smooth non-popping state transitions verified in live simulation
  CHECK: node scripts/verify_animation_fluidity.mjs
  EXPECT: ANIMATION_FLUIDITY_VERIFIED
  EVIDENCE: automatic-evidence=v1; definition-sha256=941fe16a4f8457359ac31c8e73b61ea38807c6aa135fadab11de6c41953be9a4; exit=0; EXPECT=matched; output-sha256=befd5976aef227009a1717445df4a4c01cc79354d7f3c47513c365c26052bd02; output-bytes=249; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\OG\.t3\projects\godot-hades-aaa; path=e2008eecca7c/59 entries

- [x] G5: Sakurai + Hades game feel, <= 1 frame input-to-photon latency on deterministic fixed timestep, corner correction, 120 ms input buffer, full animation cancels, tiered hitstop + impact frames, directional trauma shake, painted floor telegraphs, audio priority/adaptive intensity, and controller haptics verified in live simulation
  CHECK: node scripts/verify_combat_feel.mjs
  EXPECT: COMBAT_FEEL_VERIFIED
  EVIDENCE: automatic-evidence=v1; definition-sha256=a1b5a24f3687c3c663ef5dd38489700284097c7299b5e4c0a192f90602925e7f; exit=0; EXPECT=matched; output-sha256=130a9c39ad3c146b5811ad52470f56562125011994a6536a7f435e322d024d3f; output-bytes=305; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\OG\.t3\projects\godot-hades-aaa; path=e2008eecca7c/59 entries

- [x] G6: look development with CanvasTexture normal maps, dynamic PointLight2D braziers & combat bounce lights, contact AO, animated Styx/lava caustics, volumetric light shafts, persistent anti-tiled combat decals, ACES/AgX HDR tonemapping, biome grading, blue-noise dithering, and complete shader prewarm verified
  CHECK: node scripts/verify_look_dev.mjs
  EXPECT: LOOK_DEV_VERIFIED
  EVIDENCE: automatic-evidence=v1; definition-sha256=794a1b0daff96546bbb014aa7b97a9511736820fd340af1e42dace2a8c99f2b0; exit=0; EXPECT=matched; output-sha256=9a7c8aba1965ad1be9b3c0894646ef2c9e88e7baa4cfde0bff615d6f7bd14313; output-bytes=195; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\OG\.t3\projects\godot-hades-aaa; path=e2008eecca7c/59 entries

- [x] G7: existing roguelike loop (5+ Olympian gods, 35+ Boons, 4+ Duos, 8+ chambers, 6+ enemies, 2-phase Boss, atomic Mirror save) remains intact with zero regressions
  CHECK: node scripts/verify_roguelike_loop.mjs
  EXPECT: ROGUELIKE_LOOP_VERIFIED
  EVIDENCE: automatic-evidence=v1; definition-sha256=ed2dc4a293a79420c5736fa483d9fda20373eb75bdc4099e6c0bd97eaa309549; exit=0; EXPECT=matched; output-sha256=095d7b8ea65ea233cba1c9072bcf9783c2cb28bf9ed71e0aa730b78f3d40fd43; output-bytes=164; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\OG\.t3\projects\godot-hades-aaa; path=e2008eecca7c/59 entries

- [x] G8: real-GPU Motion & Look Cook capture runs on RTX 2080 Ti producing 1080p S01–S10 stills, side-by-side Hades plates, A/B vs R08 plates, 4 frame-by-frame 60 fps action strips, 60-second 60 fps real-input gameplay MP4, and telemetry JSON
  CHECK: node scripts/verify_gpu_captures.mjs
  EXPECT: GPU_CAPTURES_VERIFIED
  EVIDENCE: automatic-evidence=v1; definition-sha256=9ce83dec17da1b0343dfee3682741ea19eec5b2a387fa5c989c5312411b0adcd; exit=0; EXPECT=matched; output-sha256=2a5ed5e328396d9e97809418b96fa2de598f67e94020b45addff981e3ecf740d; output-bytes=128; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\OG\.t3\projects\godot-hades-aaa; path=e2008eecca7c/59 entries

- [x] G9: real-GPU 120 FPS frame pacing holds under heavy combat (avg >= 120 FPS, 1% low >= 120 FPS, p99 <= 8.33 ms, 0 post-warmup shader-compile hitches, 0 runtime errors)
  CHECK: node scripts/verify_perf_budget.mjs
  EXPECT: PERF_BUDGET_VERIFIED
  EVIDENCE: automatic-evidence=v1; definition-sha256=99e85dceb5c52aea8d18451316cfcf802dce9bb0d31c7cc4ec038853d9401e5b; exit=0; EXPECT=matched; output-sha256=8097e47938c8e904f3f596a0e9d369c991817cec39c56f3dd5e15bb81ab81fa1; output-bytes=107; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\OG\.t3\projects\godot-hades-aaa; path=e2008eecca7c/59 entries

- [ ] G10: blind cross-family Cook critics (Opus 5.5 + Astra + Fresh Neon) score >= 9.0/10 median on all 6 Motion & Look axes judged from Hades comparisons, 60 fps motion strips, and 60s gameplay clip
  CHECK: node scripts/verify_cook_scores.mjs
  EXPECT: COOK_SCORES_VERIFIED
  EVIDENCE: pending

- [x] G11: playable Windows export build succeeds via Godot 4.7.2 export preset and passes smoke verification with zero SCRIPT ERROR or ERROR lines
  CHECK: node scripts/verify_export.mjs
  EXPECT: EXPORT_VERIFIED
  EVIDENCE: automatic-evidence=v1; definition-sha256=ad8789a589e4fdadeeeadba0b16e9fbcc6346c3bef569caea79a1cf756d190cf; exit=0; EXPECT=matched; output-sha256=38e9f9e5891cfcdab70ede558422f7b29708f4ecf69ea390b8c5aff6e5dbd2b1; output-bytes=789; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\OG\.t3\projects\godot-hades-aaa; path=e2008eecca7c/59 entries
