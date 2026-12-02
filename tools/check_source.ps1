param([string]$GodotPath = 'godot')
$ErrorActionPreference = 'Stop'
$repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$reportRoot = Join-Path $repoRoot 'builds/checks'
New-Item -ItemType Directory -Path $reportRoot -Force | Out-Null
& $GodotPath --headless --editor --path $repoRoot --import *> (Join-Path $reportRoot 'source-import.log')
if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath (Join-Path $reportRoot 'source-import.log') -Pattern 'SCRIPT ERROR:|ERROR:' -Quiet)) { throw "Source import failed (exit=$LASTEXITCODE)" }
$testArgs = @('--headless','--path',$repoRoot,'--script','addons/gut/gut_cmdln.gd','-gexit')
foreach ($name in @('combat','rounds','gesture','footwork','command_gate','platform_targets','public_release')) { $testArgs += "-gtest=res://tests/test_$name.gd" }
& $GodotPath @testArgs *> (Join-Path $reportRoot 'source-tests.log')
$testExit = $LASTEXITCODE
Get-Content -LiteralPath (Join-Path $reportRoot 'source-tests.log')
if ($testExit -ne 0 -or (Select-String -LiteralPath (Join-Path $reportRoot 'source-tests.log') -Pattern 'SCRIPT ERROR:|ERROR:' -Quiet)) { throw 'Source tests failed' }
& $GodotPath --headless --path $repoRoot --quit-after 120 *> (Join-Path $reportRoot 'source-startup.log')
if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath (Join-Path $reportRoot 'source-startup.log') -Pattern 'SCRIPT ERROR:|ERROR:' -Quiet)) { throw 'Source startup failed' }
Write-Output 'PUBLIC_SOURCE_CHECKS_PASSED'
