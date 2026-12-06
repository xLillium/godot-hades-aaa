import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";

const root = process.cwd();
const errors = [];

const requiredPure = [
  "scripts/combat/combat_config.gd",
  "scripts/combat/damage_calculator.gd",
  "scripts/combat/status_system.gd",
  "scripts/combat/wall_slam_math.gd",
  "scripts/roguelike/boon_data.gd",
  "scripts/roguelike/god_registry.gd",
  "scripts/roguelike/rarity_math.gd",
  "scripts/roguelike/boon_engine.gd",
  "scripts/roguelike/chamber_pool.gd",
  "tests/test_runner.gd",
];

for (const rel of requiredPure) {
  if (!fs.existsSync(path.join(root, rel))) {
    errors.push(`Missing pure/test script: ${rel}`);
  }
}

const boonsDir = path.join(root, "resources", "boons");
const tresFiles = fs.existsSync(boonsDir)
  ? fs.readdirSync(boonsDir).filter((f) => f.endsWith(".tres"))
  : [];

if (tresFiles.length < 35) {
  errors.push(`Expected >= 35 .tres Boon resources, found ${tresFiles.length}`);
}

const gods = new Set();
let duoCount = 0;
for (const f of tresFiles) {
  const txt = fs.readFileSync(path.join(boonsDir, f), "utf8");
  const gm = txt.match(/god_id\s*=\s*"([^"]+)"/);
  if (gm && gm[1] !== "duo") gods.add(gm[1]);
  if (/is_duo\s*=\s*true/.test(txt)) duoCount++;
}
if (gods.size < 5) errors.push(`Expected >= 5 distinct Olympian gods, found ${gods.size}`);
if (duoCount < 4) errors.push(`Expected >= 4 Duo Boons, found ${duoCount}`);

if (errors.length > 0) {
  console.error("CONTENT_CHECK_FAILED:");
  for (const e of errors) console.error(" - " + e);
  process.exit(1);
}

const out = execFileSync(
  "godot_console",
  ["--headless", "--path", ".", "--script", "res://tests/test_runner.gd"],
  { cwd: root, encoding: "utf8" }
);
if (/SCRIPT ERROR|^ERROR:/m.test(out)) {
  console.error(out);
  process.exit(1);
}
console.log(`Verified ${tresFiles.length} Boon .tres files (${gods.size} gods, ${duoCount} duos) and unit tests passed.`);
console.log("CONTENT_AND_TESTS_VERIFIED");
