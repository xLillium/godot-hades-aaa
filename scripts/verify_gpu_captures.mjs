import fs from "node:fs";
import path from "node:path";

const root = process.cwd();
const latestPath = path.join(root, "cook", "latest_round.json");
if (!fs.existsSync(latestPath)) {
  console.error("Missing cook/latest_round.json — run real-GPU capture harness first.");
  process.exit(1);
}

const meta = JSON.parse(fs.readFileSync(latestPath, "utf8"));
const roundDir = path.join(root, "cook", "stills", meta.round);
const compareDir = path.join(root, "cook", "compare", meta.round);
const videoPath = path.join(root, meta.videoPath);
const telemetryPath = path.join(root, meta.telemetryPath);

const errors = [];
const expectedShots = ["S01", "S02", "S03", "S04", "S05", "S06", "S07", "S08", "S09", "S10"];
for (const s of expectedShots) {
  const p = path.join(roundDir, `${s}.png`);
  if (!fs.existsSync(p) || fs.statSync(p).size < 20000) {
    errors.push(`Missing or tiny still: ${p}`);
  }
}
if (!fs.existsSync(path.join(compareDir, "grid_part1.jpg")) && !fs.existsSync(path.join(compareDir, "all.jpg"))) {
  errors.push(`Missing side-by-side compare sheet in ${compareDir}`);
}
if (!fs.existsSync(videoPath) || fs.statSync(videoPath).size < 200000) {
  errors.push(`Missing or tiny gameplay clip: ${videoPath}`);
}
if (!fs.existsSync(telemetryPath)) {
  errors.push(`Missing GPU telemetry JSON: ${telemetryPath}`);
} else {
  const t = JSON.parse(fs.readFileSync(telemetryPath, "utf8"));
  if (!t.gpu_renderer || /headless|dummy/i.test(t.gpu_renderer)) {
    errors.push(`Telemetry was not captured on a real GPU: ${t.gpu_renderer}`);
  }
  if (Number(t.video_duration_sec || 0) < 30.0) {
    errors.push(`Gameplay clip duration ${t.video_duration_sec}s < 30s requirement`);
  }
}

if (errors.length > 0) {
  console.error("GPU_CAPTURES_FAILED:");
  for (const e of errors) console.error(" - " + e);
  process.exit(1);
}

console.log(`Verified ${meta.round}: 10 stills, compare sheets, gameplay MP4, and real-GPU telemetry.`);
console.log("GPU_CAPTURES_VERIFIED");
