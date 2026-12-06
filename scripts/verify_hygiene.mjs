import fs from "node:fs";
import path from "node:path";

const root = process.cwd();
const errors = [];

function walk(dir, out = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if ([".git", ".godot", ".forge", ".t3-orch", ".unlazy", "cook", "cook-archive", "build", "references", "node_modules"].includes(entry.name)) continue;
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) walk(full, out);
    else out.push(full);
  }
  return out;
}

const projectGodot = fs.readFileSync(path.join(root, "project.godot"), "utf8");
if (!projectGodot.includes('config/features=PackedStringArray("4.7"')) {
  errors.push("project.godot missing Godot 4.7 feature declaration");
}

const files = walk(root);
const gdFiles = files.filter((f) => f.endsWith(".gd"));
if (gdFiles.length < 15) {
  errors.push(`Expected >= 15 GDScript files, found ${gdFiles.length}`);
}

const godot3Patterns = [
  { name: "KinematicBody2D", re: /\bKinematicBody2D\b/ },
  { name: "yield()", re: /\byield\s*\(/ },
  { name: "export var (Godot 3)", re: /^\s*export\s+(?:\([^)]*\)\s+)?var\b/m },
  { name: "onready var (Godot 3)", re: /^\s*onready\s+var\b/m },
  { name: ".instance()", re: /\.instance\s*\(\s*\)/ },
  { name: "string connect()", re: /\.connect\s*\(\s*["'][a-zA-Z0-9_]+["']\s*,/ },
];

for (const gd of gdFiles) {
  const rel = path.relative(root, gd).replace(/\\/g, "/");
  const uidPath = gd + ".uid";
  if (!fs.existsSync(uidPath)) {
    errors.push(`Missing .uid sidecar for ${rel}`);
  }
  const src = fs.readFileSync(gd, "utf8");
  for (const pat of godot3Patterns) {
    if (pat.re.test(src)) {
      errors.push(`Godot 3 syntax (${pat.name}) found in ${rel}`);
    }
  }
  // Verify function signatures have explicit return types (GDScript 2.0 strict typing)
  const lines = src.split(/\r?\n/);
  for (let i = 0; i < lines.length; i++) {
    const m = lines[i].match(/^\s*(?:static\s+)?func\s+([a-zA-Z0-9_]+)\s*\([^)]*\)\s*:/);
    if (m) {
      errors.push(`Missing return type annotation on func ${m[1]} in ${rel}:${i + 1}`);
    }
  }
}

if (errors.length > 0) {
  console.error("HYGIENE_FAILED:");
  for (const e of errors) console.error(" - " + e);
  process.exit(1);
}

console.log(`Checked ${gdFiles.length} GDScript 2.0 files + .uid sidecars with zero Godot 3 syntax.`);
console.log("HYGIENE_VERIFIED");
