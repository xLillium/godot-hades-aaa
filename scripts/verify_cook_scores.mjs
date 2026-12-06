import fs from "node:fs";
import path from "node:path";

const root = process.cwd();
const scoresPath = path.join(root, "cook", "critic_scores.json");
if (!fs.existsSync(scoresPath)) {
  console.error("Missing cook/critic_scores.json — run blind cross-family Motion & Look Cook critics first.");
  process.exit(1);
}

const data = JSON.parse(fs.readFileSync(scoresPath, "utf8").replace(/^\uFEFF/, ""));
const axes = [
  "animation_fluidity",
  "combat_feel_weight",
  "lighting_materials_atmosphere",
  "readability_vfx_telegraphs",
  "art_direction_hades_fidelity",
  "frame_pacing_stability",
];

const rounds = data.rounds || [];
if (rounds.length < 1) {
  console.error("No Cook rounds recorded in cook/critic_scores.json");
  process.exit(1);
}

const latest = rounds[rounds.length - 1];
const critics = latest.critics || [];
if (critics.length < 3) {
  console.error(`Need >= 3 blind cross-family critics (Opus + Astra + Fresh Neon), found ${critics.length}`);
  process.exit(1);
}
const families = new Set(critics.map((c) => c.family));
if (families.size < 3) {
  console.error("Critics must span 3 distinct model families (claude, codex, antigravity).");
  process.exit(1);
}

function median(nums) {
  const s = [...nums].sort((a, b) => a - b);
  const mid = Math.floor(s.length / 2);
  return s.length % 2 === 0 ? (s[mid - 1] + s[mid]) / 2 : s[mid];
}

const errors = [];
const summary = [];
for (const axis of axes) {
  const vals = critics.map((c) => Number(c.scores?.[axis] ?? 0));
  const med = median(vals);
  summary.push(`${axis}=${med.toFixed(2)}`);
  if (med < 9.0) {
    errors.push(`Axis ${axis} median ${med.toFixed(2)} < 9.0`);
  }
}

if (errors.length > 0) {
  console.error(`COOK_SCORES_BELOW_BAR (${latest.round}):`);
  for (const e of errors) console.error(" - " + e);
  process.exit(1);
}

console.log(`Cook ${latest.round} (${critics.length} blind critics, ${families.size} families): ${summary.join(", ")}`);
console.log("COOK_SCORES_VERIFIED");
