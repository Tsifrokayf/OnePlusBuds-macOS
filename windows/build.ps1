# Build OnePlus Buds for Windows (.NET 8 WPF)
# Usage:
#   .\build.ps1                  # Framework-dependent Release build (small, needs .NET 8 Desktop Runtime)
#   .\build.ps1 -SelfContained   # Standalone single-file exe (bundles .NET 8 Runtime)
param(
    [switch]$SelfContained,
    [string]$Configuration = "Release",
    [string]$Runtime = "win-x64"
)

$ErrorActionPreference = "Stop"
$proj = Join-Path $PSScriptRoot "OnePlusBuds4\OnePlusBuds4.csproj"
$outDir = Join-Path $PSScriptRoot "dist"

Write-Host "Building OnePlus Buds ($Configuration, $Runtime, SelfContained=$SelfContained)..." -ForegroundColor Cyan

# Stop any running instance so dist\OnePlusBuds.exe isn't locked
$running = Get-Process -Name "OnePlusBuds" -ErrorAction SilentlyContinue
if ($running) {
    Write-Host "Stopping running OnePlusBuds.exe..." -ForegroundColor Yellow
    $running | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 500
}

if ($SelfContained) {
    dotnet publish $proj `
        -c $Configuration `
        -r $Runtime `
        --self-contained true `
        -p:PublishSingleFile=true `
        -p:IncludeNativeLibrariesForSelfExtract=true `
        -p:EnableCompressionInSingleFile=true `
        -o $outDir
} else {
    dotnet publish $proj `
        -c $Configuration `
        -r $Runtime `
        --self-contained false `
        -p:PublishSingleFile=true `
        -o $outDir
}

if ($LASTEXITCODE -ne 0) {
    Write-Host "Build failed (exit code $LASTEXITCODE)." -ForegroundColor Red
    exit $LASTEXITCODE
}

Write-Host "Build complete -> $outDir\OnePlusBuds.exe" -ForegroundColor Green
