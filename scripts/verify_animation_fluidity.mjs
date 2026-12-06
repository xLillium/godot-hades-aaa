import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { execFileSync } from "node:child_process";

const root = process.cwd();
const errors = [];

// 1. Scan assets/sprites/** for duplicate PNGs (zero duplicate static pose files allowed)
function walkPngs(dir, out = []) {
  if (!fs.existsSync(dir)) return out;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) walkPngs(full, out);
    else if (entry.name.endsWith(".png")) out.push(full);
  }
  return out;
}

const spriteDir = path.join(root, "assets", "sprites");
const allPngs = walkPngs(spriteDir);
const byHash = new Map();
for (const p of allPngs) {
  const hash = crypto.createHash("sha256").update(fs.readFileSync(p)).digest("hex");
  const rel = path.relative(root, p).replace(/\\/g, "/");
  if (byHash.has(hash)) {
    errors.push(`Duplicate static sprite PNG: ${rel} is byte-identical to ${byHash.get(hash)}`);
  } else {
    byHash.set(hash, rel);
  }
}

// 2. Verify multi-frame animation sheets exist for Kaelen, Nyxara, and all 6 enemies
const sheetDir = path.join(spriteDir, "sheets");
const requiredActors = [
  "kaelen",
  "nyxara",
  "aegis_hoplite",
  "shade_stalker",
  "stygian_brute",
  "wraith_weaver",
  "ashen_bombardier",
  "cinder_skull",
];
if (!fs.existsSync(sheetDir)) {
  errors.push("Missing assets/sprites/sheets/ directory for multi-frame animation sheets");
} else {
  const manifestPath = path.join(sheetDir, "manifest.json");
  if (!fs.existsSync(manifestPath)) {
    errors.push("Missing assets/sprites/sheets/manifest.json");
  } else {
    const manifest = JSON.parse(fs.readFileSync(manifestPath, "utf8").replace(/^\uFEFF/, ""));
    for (const actor of requiredActors) {
      const entry = manifest.actors?.[actor];
      if (!entry || !entry.clips) {
        errors.push(`Manifest missing multi-frame clips for actor '${actor}'`);
        continue;
      }
      const clipNames = Object.keys(entry.clips);
      const minClips = actor === "kaelen" ? 8 : 4;
      if (clipNames.length < minClips) {
        errors.push(`Actor '${actor}' has ${clipNames.length} clips, need >= ${minClips}`);
      }
      for (const [cname, cdata] of Object.entries(entry.clips)) {
        const frames = Number(cdata.frames || 0);
        if (frames < 3) {
          errors.push(`Actor '${actor}' clip '${cname}' has only ${frames} frames (need >= 3)`);
        }
        const sheetFile = path.join(root, cdata.sheet || "");
        if (!fs.existsSync(sheetFile) || fs.statSync(sheetFile).size < 2048) {
          errors.push(`Missing or tiny sheet file for ${actor}/${cname}: ${cdata.sheet}`);
        }
      }
    }
  }
}

if (errors.length > 0) {
  console.error("ANIMATION_FLUIDITY_ASSET_FAILED:");
  for (const e of errors) console.error(" - " + e);
  process.exit(1);
}

// 3. Run headless Godot live animation & secondary motion simulation check
const out = execFileSync(
  "godot_console",
  ["--headless", "--path", ".", "res://tests/verify_animation_sim.tscn"],
  { cwd: root, encoding: "utf8" }
);
console.log(out.trim());
if (/SCRIPT ERROR|^ERROR:/m.test(out) || !out.includes("ANIMATION_SIM_ALL_OK")) {
  process.exit(1);
}

console.log(`Verified ${allPngs.length} unique sprite PNGs (0 duplicates) + live multi-frame rig simulation.`);
console.log("ANIMATION_FLUIDITY_VERIFIED");
