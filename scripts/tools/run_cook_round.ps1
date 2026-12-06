param(
    [string]$Round = "r01",
    [switch]$SkipVideo
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Push-Location $projectRoot

try {
    New-Item -ItemType Directory -Force -Path "cook/stills/$Round", "cook/compare/$Round", "cook/telemetry", "cook/clips" | Out-Null

    Write-Host "[1/5] Real-GPU 1080p Benchmark + 10 Stills + 4 Motion Strips ($Round)..."
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $capLog = (& godot_console --path . --windowed --resolution 1920x1080 -- --gpu-capture --round $Round 2>&1 | Out-String)
    $capCode = $LASTEXITCODE
    $ErrorActionPreference = $prevEap
    $capLog | Set-Content "cook/telemetry/${Round}_capture.log" -Encoding UTF8
    if ($capCode -ne 0) {
        Write-Host $capLog
        throw "GPU capture failed with exit code $capCode"
    }
    $errLines = ($capLog -split "`r?`n") | Where-Object { $_ -match "SCRIPT ERROR|^ERROR:" }
    if ($errLines.Count -gt 0) {
        Write-Host "Runtime errors during GPU capture:" -ForegroundColor Red
        $errLines | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
        throw "Runtime errors found in GPU capture log"
    }

    Write-Host "[2/5] Stitching 4 frame-by-frame 60fps action motion strips..."
    $strips = @("kaelen_combo", "kaelen_dash_run", "nyxara_action", "enemies_action")
    foreach ($st in $strips) {
        $pattern = "cook/stills/$Round/strips/$st/f%02d.png"
        $outStrip = "cook/compare/$Round/strip_$st.jpg"
        $ErrorActionPreference = "Continue"
        & ffmpeg -y -loglevel error -framerate 1 -i $pattern -vf "scale=640:360,tile=4x2:padding=4:margin=4:color=0x101014" -frames:v 1 -q:v 2 $outStrip
        $ffSt = $LASTEXITCODE
        $ErrorActionPreference = $prevEap
        if ($ffSt -ne 0) { throw "ffmpeg failed stitching motion strip $st ($ffSt)" }
    }

    $videoRel = "cook/clips/${Round}_gameplay_60fps.mp4"
    if (-not $SkipVideo) {
        Write-Host "[3/5] Real-GPU 60-second 60 FPS Gameplay Video Capture ($Round)..."
        $rawAvi = "cook/clips/${Round}_raw.avi"
        if (Test-Path $rawAvi) { Remove-Item $rawAvi -Force }
        $ErrorActionPreference = "Continue"
        $movLog = (& godot_console --path . --windowed --resolution 1280x720 --write-movie $rawAvi --fixed-fps 60 -- --gpu-capture --gpu-movie --round $Round 2>&1 | Out-String)
        $movCode = $LASTEXITCODE
        $ErrorActionPreference = $prevEap
        $movLog | Set-Content "cook/telemetry/${Round}_movie.log" -Encoding UTF8
        if ($movCode -ne 0 -or -not (Test-Path $rawAvi)) {
            Write-Host $movLog
            throw "GPU movie capture failed (exit $movCode)"
        }
        Write-Host "  Transcoding to 60 FPS H.264 MP4 + 4x4 clip contact sheet..."
        $ErrorActionPreference = "Continue"
        & ffmpeg -y -loglevel error -i $rawAvi -r 60 -c:v libx264 -preset fast -crf 19 -pix_fmt yuv420p -movflags +faststart $videoRel
        $ff1 = $LASTEXITCODE
        & ffmpeg -y -loglevel error -i $videoRel -vf "fps=16/60,scale=480:-1,tile=4x4:padding=4:color=0x101014" -frames:v 1 -q:v 2 "cook/compare/$Round/clip_contact_sheet.jpg"
        $ff2 = $LASTEXITCODE
        $ErrorActionPreference = $prevEap
        if ($ff1 -ne 0 -or $ff2 -ne 0) { throw "ffmpeg transcode/sheet failed ($ff1 / $ff2)" }
        Remove-Item $rawAvi -Force
    }

    Write-Host "[4/5] Building side-by-side Hades comparison plates + A/B vs archived R08..."
    $sbs = "C:/Users/OG/.agents/skills/cook/scripts/side-by-side.mjs"
    & node $sbs --out "cook/compare/$Round/grid_part1.jpg" `
        "cook/refs/R01.jpg" "cook/stills/$Round/S01.png" `
        "cook/refs/R04.jpg" "cook/stills/$Round/S02.png" `
        "cook/refs/R08.jpg" "cook/stills/$Round/S03.png" `
        "cook/refs/R03.jpg" "cook/stills/$Round/S04.png" `
        "cook/refs/R09.jpg" "cook/stills/$Round/S05.png"
    & node $sbs --out "cook/compare/$Round/grid_part2.jpg" `
        "cook/refs/R10.jpg" "cook/stills/$Round/S06.png" `
        "cook/refs/R02.jpg" "cook/stills/$Round/S07.png" `
        "cook/refs/R06.jpg" "cook/stills/$Round/S08.png" `
        "cook/refs/R05.jpg" "cook/stills/$Round/S09.png" `
        "cook/refs/R11.jpg" "cook/stills/$Round/S10.png"

    $r08Dir = "cook-archive/2026-12-06-r08/stills/r08"
    if (Test-Path "$r08Dir/S01.png") {
        & node $sbs --out "cook/compare/$Round/ab_vs_r08.jpg" `
            "$r08Dir/S01.png" "cook/stills/$Round/S01.png" `
            "$r08Dir/S02.png" "cook/stills/$Round/S02.png" `
            "$r08Dir/S03.png" "cook/stills/$Round/S03.png" `
            "$r08Dir/S04.png" "cook/stills/$Round/S04.png" `
            "$r08Dir/S05.png" "cook/stills/$Round/S05.png" `
            "$r08Dir/S08.png" "cook/stills/$Round/S08.png"
    }

    Write-Host "[5/5] Writing cook/latest_round.json (BOM-free UTF-8)..."
    $latest = @{
        round = $Round
        telemetryPath = "cook/telemetry/$Round.json"
        videoPath = $videoRel
        stillsDir = "cook/stills/$Round"
        compareDir = "cook/compare/$Round"
    } | ConvertTo-Json -Depth 4
    [System.IO.File]::WriteAllText((Join-Path $projectRoot "cook/latest_round.json"), $latest, (New-Object System.Text.UTF8Encoding $false))

    Get-Content "cook/telemetry/$Round.json"
    Write-Host "COOK_ROUND_CAPTURED: $Round"
}
finally {
    Pop-Location
}
