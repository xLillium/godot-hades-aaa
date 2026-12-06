import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";

const root = process.cwd();
const exePath = path.join(root, "build", "windows", "STYXBORN.exe");
const pckPath = path.join(root, "build", "windows", "STYXBORN.pck");

if (!fs.existsSync(path.join(root, "export_presets.cfg"))) {
  console.error("Missing export_presets.cfg");
  process.exit(1);
}

let mode = "";
let out = "";
if (fs.existsSync(exePath) && fs.statSync(exePath).size > 1_000_000) {
  mode = "exe";
  out = execFileSync(exePath, ["--headless", "--quit-after", "120"], { cwd: root, encoding: "utf8" });
} else if (fs.existsSync(pckPath) && fs.statSync(pckPath).size > 100_000) {
  mode = "pck";
  out = execFileSync("godot_console", ["--headless", "--main-pack", pckPath, "--quit-after", "120"], { cwd: root, encoding: "utf8" });
} else {
  console.error("No exported Windows build found at build/windows/STYXBORN.exe or STYXBORN.pck");
  process.exit(1);
}

if (/SCRIPT ERROR|^ERROR:/m.test(out)) {
  console.error("Export smoke run had errors:\n" + out);
  process.exit(1);
}

console.log(`Export smoke verified (${mode}): zero SCRIPT ERROR / ERROR lines.`);
console.log("EXPORT_VERIFIED");
