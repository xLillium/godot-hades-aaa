import fs from "node:fs";
import path from "node:path";

const root = process.cwd();
const latestPath = path.join(root, "cook", "latest_round.json");
if (!fs.existsSync(latestPath)) {
  console.error("Missing cook/latest_round.json");
  process.exit(1);
}

const meta = JSON.parse(fs.readFileSync(latestPath, "utf8").replace(/^\uFEFF/, ""));
const telemetryPath = path.join(root, meta.telemetryPath);
if (!fs.existsSync(telemetryPath)) {
  console.error(`Missing telemetry: ${telemetryPath}`);
  process.exit(1);
}

const t = JSON.parse(fs.readFileSync(telemetryPath, "utf8").replace(/^\uFEFF/, ""));
const errors = [];
const avgFps = Number(t.avg_fps || 0);
const onePctLow = Number(t.one_pct_low_fps || 0);
const p99Ms = Number(t.p99_frame_ms || 999);
const hitches = Number(t.shader_hitches_post_warmup ?? 999);
const runtimeErrors = Number(t.runtime_errors ?? 999);

if (avgFps < 120.0) errors.push(`avg_fps ${avgFps.toFixed(1)} < 120.0`);
if (onePctLow < 120.0) errors.push(`one_pct_low_fps ${onePctLow.toFixed(1)} < 120.0`);
if (p99Ms > 8.33) errors.push(`p99_frame_ms ${p99Ms.toFixed(2)} > 8.33 (120 FPS 1% low ceiling)`);
if (hitches > 0) errors.push(`shader_hitches_post_warmup ${hitches} > 0`);
if (runtimeErrors > 0) errors.push(`runtime_errors ${runtimeErrors} > 0`);

if (errors.length > 0) {
  console.error("PERF_BUDGET_FAILED:");
  for (const e of errors) console.error(" - " + e);
  process.exit(1);
}

console.log(`Perf verified: avg=${avgFps.toFixed(1)} FPS, 1%low=${onePctLow.toFixed(1)} FPS, p99=${p99Ms.toFixed(2)} ms, hitches=${hitches}, draw_calls=${t.avg_draw_calls}`);
console.log("PERF_BUDGET_VERIFIED");
