import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";

const root = process.cwd();

// 1. Run existing art & audio asset inventory check
const artOut = execFileSync(
  "node",
  [path.join(root, "scripts", "verify_art_and_audio.mjs")],
  { cwd: root, encoding: "utf8" }
);
console.log(artOut.trim());
if (!artOut.includes("ART_AND_AUDIO_VERIFIED")) {
  process.exit(1);
}

// 2. Run headless look-dev, normal-map, dynamic light, post-process & shader compilation check
const lookOut = execFileSync(
  "godot_console",
  ["--headless", "--path", ".", "res://tests/verify_lookdev_sim.tscn"],
  { cwd: root, encoding: "utf8" }
);
console.log(lookOut.trim());
if (/SCRIPT ERROR|SHADER ERROR|Shader compilation failed|^ERROR:/m.test(lookOut) || !lookOut.includes("LOOKDEV_SIM_ALL_OK")) {
  process.exit(1);
}

console.log("LOOK_DEV_VERIFIED");
