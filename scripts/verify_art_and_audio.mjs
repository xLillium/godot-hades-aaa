import fs from "node:fs";
import path from "node:path";

const root = process.cwd();
const errors = [];

const requiredDirs = [
  { dir: "assets/portraits", ext: ".png", min: 7, label: "portraits" },
  { dir: "assets/sprites", ext: ".png", min: 8, label: "sprites/props" },
  { dir: "assets/icons", ext: ".png", min: 6, label: "heraldic god crests" },
  { dir: "assets/tiles", ext: ".png", min: 2, label: "tiles/key art" },
  { dir: "shaders", ext: ".gdshader", min: 8, label: "custom CanvasItem shaders" },
  { dir: "assets/audio/music", ext: ".wav", min: 4, label: "music loops" },
  { dir: "assets/audio/sfx", ext: ".wav", min: 20, label: "layered SFX" },
];

for (const req of requiredDirs) {
  const full = path.join(root, req.dir);
  if (!fs.existsSync(full)) {
    errors.push(`Missing directory: ${req.dir}`);
    continue;
  }
  const files = fs.readdirSync(full).filter((f) => f.endsWith(req.ext));
  if (files.length < req.min) {
    errors.push(`${req.label} (${req.dir}): expected >= ${req.min} ${req.ext}, found ${files.length}`);
  }
  for (const f of files) {
    const st = fs.statSync(path.join(full, f));
    if (st.size < 512) {
      errors.push(`Asset too small / empty: ${req.dir}/${f} (${st.size} bytes)`);
    }
  }
}

if (errors.length > 0) {
  console.error("ART_AND_AUDIO_FAILED:");
  for (const e of errors) console.error(" - " + e);
  process.exit(1);
}

console.log("ART_AND_AUDIO_VERIFIED");
