$ErrorActionPreference = "Stop"

$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location $projectRoot

function Assert-CleanLog {
    param(
        [string]$Label,
        [string]$LogText
    )
    $lines = $LogText -split "`r?`n"
    $bad = @()
    foreach ($line in $lines) {
        if ($line -match "SCRIPT ERROR" -or $line -match "^ERROR:" -or $line -match "Parse Error:" -or $line -match "BROKEN_SCRIPT:") {
            # Ignore benign headless shutdown leak noise only if explicitly empty
            $bad += $line
        }
        elseif ($line -match "^WARNING:" -and $line -notmatch "ObjectDB instances leaked") {
            $bad += $line
        }
    }
    if ($bad.Count -gt 0) {
        Write-Host "[$Label] FAILED with errors/warnings:" -ForegroundColor Red
        $bad | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
        exit 1
    }
}

try {
    Write-Host "[1/4] Godot 4.7.2 headless import..."
    $impOut = (& godot_console --headless --path . --import 2>&1 | Out-String)
    if ($LASTEXITCODE -ne 0) {
        Write-Host $impOut
        throw "Import failed with exit code $LASTEXITCODE"
    }
    Assert-CleanLog -Label "import" -LogText $impOut

    Write-Host "[2/4] Check-only on pure standalone scripts + full SceneTree compile check..."
    $pureDirs = @("scripts/combat", "scripts/roguelike")
    foreach ($d in $pureDirs) {
        if (Test-Path $d) {
            Get-ChildItem -Path $d -Filter *.gd -Recurse | ForEach-Object {
                $rel = "res://" + ($_.FullName.Substring($projectRoot.Length + 1) -replace "\\", "/")
                $coOut = (& godot_console --headless --path . --check-only --script $rel 2>&1 | Out-String)
                if ($LASTEXITCODE -ne 0) {
                    Write-Host $coOut
                    throw "--check-only failed on $rel"
                }
                Assert-CleanLog -Label "check-only:$rel" -LogText $coOut
            }
        }
    }
    $compOut = (& godot_console --headless --path . --script res://scripts/tools/check_scripts_compile.gd 2>&1 | Out-String)
    if ($LASTEXITCODE -ne 0) {
        Write-Host $compOut
        throw "Compile check failed with exit code $LASTEXITCODE"
    }
    Assert-CleanLog -Label "compile" -LogText $compOut
    Write-Host ($compOut.Trim())

    Write-Host "[3/4] Pure headless unit tests..."
    if (Test-Path "tests/test_runner.gd") {
        $testOut = (& godot_console --headless --path . --script res://tests/test_runner.gd 2>&1 | Out-String)
        Write-Host ($testOut.Trim())
        if ($LASTEXITCODE -ne 0) {
            throw "Unit tests failed with exit code $LASTEXITCODE"
        }
        Assert-CleanLog -Label "unit-tests" -LogText $testOut
    }
    else {
        Write-Host "  (tests/test_runner.gd not yet created)"
    }

    Write-Host "[4/4] Headless boot & soak check (180 frames)..."
    $soakOut = (& godot_console --headless --path . --quit-after 180 2>&1 | Out-String)
    if ($LASTEXITCODE -ne 0) {
        Write-Host $soakOut
        throw "Soak check failed with exit code $LASTEXITCODE"
    }
    Assert-CleanLog -Label "soak" -LogText $soakOut

    Write-Host "CHECK_PS1_ALL_PASSED"
    exit 0
}
finally {
    Pop-Location
}
