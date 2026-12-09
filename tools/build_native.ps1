# Build the native distributions from the same Godot project and rules data.
[CmdletBinding()]
param(
    [string]$GodotExe = $env:GODOT_EXE,
    [ValidateSet('All', 'Windows', 'Android')][string]$Platform = 'All',
    [string]$AndroidSdk = "$env:LOCALAPPDATA/Android/Sdk",
    [string]$SigningDir = "$env:LOCALAPPDATA/ArknightsFit/signing"
)

$ErrorActionPreference = 'Stop'
if (-not $GodotExe) { $GodotExe = 'D:/你的世界/Godot_v4.5-stable_win64.exe' }
$GodotExe = (Resolve-Path -LiteralPath $GodotExe).Path
$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path $root 'godot'
$dist = Join-Path $root 'dist'
$logDir = Join-Path $dist 'build-logs'
$stage = Join-Path $dist ('.native-' + [guid]::NewGuid().ToString('N'))

function Invoke-Checked {
    param([string]$Exe, [string[]]$Arguments)
    & $Exe @Arguments | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "$([IO.Path]::GetFileName($Exe)) exited with code $LASTEXITCODE" }
}

if ($Platform -ne 'Windows') {
    $buildTools = Join-Path $AndroidSdk 'build-tools/35.0.0'
    $aligner = (Resolve-Path -LiteralPath (Join-Path $buildTools 'zipalign.exe')).Path
    $signer = (Resolve-Path -LiteralPath (Join-Path $buildTools 'apksigner.bat')).Path
    $key = (Resolve-Path -LiteralPath (Join-Path $SigningDir 'release.p12')).Path
    $credential = Join-Path $SigningDir 'release-password.dpapi'
    if (-not $env:AK_FIT_SIGNING_PASSWORD -and -not (Test-Path -LiteralPath $credential -PathType Leaf)) {
        throw 'Supply AK_FIT_SIGNING_PASSWORD or the original Windows-user DPAPI password file.'
    }
}

New-Item -ItemType Directory -Path $logDir, $stage -Force | Out-Null
$previousPassword = $env:AK_FIT_SIGNING_PASSWORD
try {
    Invoke-Checked (Get-Command node.exe).Source @((Join-Path $PSScriptRoot 'gen_data.js'))
    Invoke-Checked $GodotExe @('--headless', '--path', $project, '--import', '--log-file', (Join-Path $logDir 'import.log'))
    Invoke-Checked $GodotExe @('--headless', '--path', $project, '--script', 'res://Tests/PortraitReleaseCheck.gd', '--log-file', (Join-Path $logDir 'portrait-release-check.log'))
    if ($Platform -ne 'Android') {
        $game = Join-Path $stage 'Arknights-Fit.exe'
        $fontLicense = Join-Path $stage 'SourceHanSerif-LICENSE.txt'
        $zip = Join-Path $stage 'Arknights-Fit-Windows-x64.zip'
        Invoke-Checked $GodotExe @('--headless', '--path', $project, '--export-release', 'Windows x64', $game, '--log-file', (Join-Path $logDir 'windows.log'))
        Copy-Item -LiteralPath (Join-Path $project 'Assets/Fonts/SourceHanSerif-LICENSE.txt') -Destination $fontLicense
        Compress-Archive -LiteralPath @($game, $fontLicense) -DestinationPath $zip
        Move-Item -LiteralPath $zip -Destination (Join-Path $dist 'Arknights-Fit-Windows-x64.zip') -Force
        Move-Item -LiteralPath $game -Destination (Join-Path $dist 'Arknights-Fit.exe') -Force
    }
    if ($Platform -ne 'Windows') {
        $unsigned = Join-Path $stage 'unsigned.apk'
        $aligned = Join-Path $stage 'aligned.apk'
        $signed = Join-Path $stage 'Arknights-Fit-Android.apk'
        Invoke-Checked $GodotExe @('--headless', '--path', $project, '--export-release', 'Android APK', $unsigned, '--log-file', (Join-Path $logDir 'android.log'))
        Invoke-Checked $aligner @('-P', '16', '-f', '4', $unsigned, $aligned)
        if (-not $env:AK_FIT_SIGNING_PASSWORD) {
            $secure = Get-Content -LiteralPath $credential | ConvertTo-SecureString
            $env:AK_FIT_SIGNING_PASSWORD = [System.Net.NetworkCredential]::new('', $secure).Password
        }
        Invoke-Checked $signer @('sign', '--ks', $key, '--ks-key-alias', 'arknights-fit', '--ks-pass', 'env:AK_FIT_SIGNING_PASSWORD', '--v4-signing-enabled', 'false', '--out', $signed, $aligned)
        Invoke-Checked $signer @('verify', '--verbose', $signed)
        Invoke-Checked $aligner @('-c', '-P', '16', '4', $signed)
        Move-Item -LiteralPath $signed -Destination (Join-Path $dist 'Arknights-Fit-Android.apk') -Force
    }
} finally {
    $env:AK_FIT_SIGNING_PASSWORD = $previousPassword
    # Only files created by this invocation live in its unique staging directory.
    Get-ChildItem -LiteralPath $stage -File -Force | Remove-Item -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $stage -ErrorAction SilentlyContinue
}
