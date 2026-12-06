import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";

const root = process.cwd();
const simScript = path.join(root, "tests", "verify_combat_sim.gd");
if (!fs.existsSync(simScript)) {
  console.error("Missing tests/verify_combat_sim.gd");
  process.exit(1);
}

const out = execFileSync(
  "godot_console",
  ["--headless", "--path", ".", "--script", "res://tests/verify_combat_sim.gd"],
  { cwd: root, encoding: "utf8" }
);
console.log(out.trim());
if (/SCRIPT ERROR|^ERROR:/m.test(out) || !out.includes("COMBAT_SIM_ALL_OK")) {
  process.exit(1);
}
console.log("COMBAT_KIT_VERIFIED");
