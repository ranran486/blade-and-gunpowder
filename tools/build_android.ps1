param(
    [string]$GodotPath = 'godot',
    [string]$JavaHome = $env:JAVA_HOME,
    [string]$Destination = ''
)
$ErrorActionPreference = 'Stop'
$repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$localKey = Join-Path $repoRoot '.godot\android_debug.keystore'
if (-not (Test-Path -LiteralPath $GodotPath)) {
    $godotCommand = Get-Command $GodotPath -CommandType Application -ErrorAction SilentlyContinue
    if ($null -eq $godotCommand) { throw 'Godot executable not found; supply -GodotPath' }
    $GodotPath = $godotCommand.Source
}
if ([string]::IsNullOrWhiteSpace($JavaHome) -or -not (Test-Path -LiteralPath (Join-Path $JavaHome 'bin/keytool.exe'))) { throw 'JDK not found; set JAVA_HOME or supply -JavaHome' }
if (-not (Test-Path -LiteralPath $localKey)) {
    New-Item -ItemType Directory -Path (Join-Path $repoRoot '.godot') -Force | Out-Null
    & (Join-Path $JavaHome 'bin\keytool.exe') -genkeypair -keystore $localKey -storepass android -keypass android -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=Android Debug,O=Blade and Gunpowder,C=CN'
    if ($LASTEXITCODE -ne 0) { throw 'Debug signing key generation failed' }
}
if ([string]::IsNullOrEmpty($Destination)) {
    $projectText = [IO.File]::ReadAllText((Join-Path $repoRoot 'project.godot'))
    $versionMatch = [regex]::Match($projectText,'config/version="([^"]+)"')
    if (-not $versionMatch.Success) { throw 'Project version missing' }
    New-Item -ItemType Directory -Path (Join-Path $repoRoot 'exports') -Force | Out-Null
    $Destination = Join-Path (Join-Path $repoRoot 'exports') ("blade-and-gunpowder-v" + $versionMatch.Groups[1].Value + '.apk')
}
$env:GODOT_ANDROID_KEYSTORE_DEBUG_PATH = $localKey
$env:GODOT_ANDROID_KEYSTORE_DEBUG_USER = 'androiddebugkey'
$env:GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD = 'android'
& $GodotPath --headless --path $repoRoot --export-debug Android $Destination
if ($LASTEXITCODE -ne 0) { throw 'Android export failed' }
if (-not (Test-Path -LiteralPath $Destination)) { throw 'APK output missing' }
Write-Output "APK_BUILD_COMPLETE: $Destination"
