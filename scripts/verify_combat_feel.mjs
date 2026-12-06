import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";

const root = process.cwd();

// 1. Run existing combat kit simulation (zero regressions)
const kitOut = execFileSync(
  "node",
  [path.join(root, "scripts", "verify_combat_kit.mjs")],
  { cwd: root, encoding: "utf8" }
);
console.log(kitOut.trim());
if (!kitOut.includes("COMBAT_KIT_VERIFIED")) {
  process.exit(1);
}

// 2. Run Sakurai + Hades combat feel, latency, corner-correction, hitstop, telegraph, audio & haptics sim
const feelOut = execFileSync(
  "godot_console",
  ["--headless", "--path", ".", "res://tests/verify_feel_sim.tscn"],
  { cwd: root, encoding: "utf8" }
);
console.log(feelOut.trim());
if (/SCRIPT ERROR|^ERROR:/m.test(feelOut) || !feelOut.includes("FEEL_SIM_ALL_OK")) {
  process.exit(1);
}

console.log("COMBAT_FEEL_VERIFIED");
