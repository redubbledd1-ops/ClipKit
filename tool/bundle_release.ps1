# Builds ClipKit in release mode and copies ffmpeg.exe/ffprobe.exe next
# to clipkit.exe, so the Release folder is a self-contained, shippable
# app (no "FFmpeg not found" on a machine without it installed).
#
# Usage:
#   .\tool\bundle_release.ps1
#   .\tool\bundle_release.ps1 -FfmpegDir "C:\path\to\ffmpeg\bin"
#
# Without -FfmpegDir, it looks for an extracted ffmpeg-*/bin folder next
# to the project (e.g. a gyan.dev full build zip) -- the same dev
# convenience FfmpegPaths.dart falls back to.

param(
    [string]$FfmpegDir = ""
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot

if (-not $FfmpegDir) {
    $candidate = Get-ChildItem -Path $projectRoot -Directory -Filter "ffmpeg-*" -ErrorAction SilentlyContinue |
        Where-Object { Test-Path (Join-Path $_.FullName "bin\ffmpeg.exe") } |
        Select-Object -First 1
    if (-not $candidate) {
        Write-Error "No ffmpeg-*/bin folder found next to the project, and -FfmpegDir wasn't given."
    }
    $FfmpegDir = Join-Path $candidate.FullName "bin"
}

$ffmpegExe = Join-Path $FfmpegDir "ffmpeg.exe"
$ffprobeExe = Join-Path $FfmpegDir "ffprobe.exe"
if (-not (Test-Path $ffmpegExe) -or -not (Test-Path $ffprobeExe)) {
    Write-Error "ffmpeg.exe / ffprobe.exe not found in $FfmpegDir"
}

Write-Host "Using ffmpeg from: $FfmpegDir"

Push-Location $projectRoot
try {
    flutter build windows --release
} finally {
    Pop-Location
}

$releaseDir = Join-Path $projectRoot "build\windows\x64\runner\Release"
Copy-Item $ffmpegExe $releaseDir -Force
Copy-Item $ffprobeExe $releaseDir -Force

Write-Host "Bundled ffmpeg.exe and ffprobe.exe into $releaseDir"
Write-Host "Release build ready at: $releaseDir\clipkit.exe"
