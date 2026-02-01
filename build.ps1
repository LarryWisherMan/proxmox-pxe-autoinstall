#Requires -Version 5.1
<#
.SYNOPSIS
    Proxmox PXE Auto-Install Builder for Windows
.DESCRIPTION
    Builds a custom initrd with embedded Proxmox auto-install ISO for PXE booting.
.EXAMPLE
    .\build.ps1
#>

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host "=== Proxmox PXE Auto-Install Builder ===" -ForegroundColor Cyan
Write-Host ""

# -----------------------------------------------------------------------------
# Load environment file
# -----------------------------------------------------------------------------
$EnvFile = $null
$EnvVars = @{}

if (Test-Path "$ScriptDir\.env") {
    $EnvFile = "$ScriptDir\.env"
    Write-Host "Loading configuration from .env" -ForegroundColor Green
} elseif (Test-Path "$ScriptDir\default.env") {
    $EnvFile = "$ScriptDir\default.env"
    Write-Host "Loading configuration from default.env" -ForegroundColor Green
}

if ($EnvFile) {
    Get-Content $EnvFile | ForEach-Object {
        $line = $_.Trim()
        # Skip comments and empty lines
        if ($line -and -not $line.StartsWith("#")) {
            $parts = $line -split "=", 2
            if ($parts.Count -eq 2) {
                $key = $parts[0].Trim()
                $value = $parts[1].Trim()
                $EnvVars[$key] = $value
            }
        }
    }
}

# -----------------------------------------------------------------------------
# Check for required input files
# -----------------------------------------------------------------------------
$IsoFiles = Get-ChildItem -Path "$ScriptDir\input" -Filter "*.iso" -ErrorAction SilentlyContinue
if (-not $IsoFiles) {
    Write-Host "ERROR: No ISO file found in input/" -ForegroundColor Red
    Write-Host "Please place a Proxmox VE ISO in the input directory"
    exit 1
}

if (-not (Test-Path "$ScriptDir\input\answer.toml")) {
    Write-Host "ERROR: No answer.toml found in input/" -ForegroundColor Red
    Write-Host "Please copy answer.toml.example to input/answer.toml and edit it"
    exit 1
}

# -----------------------------------------------------------------------------
# Create output directory
# -----------------------------------------------------------------------------
if (-not (Test-Path "$ScriptDir\output")) {
    New-Item -ItemType Directory -Path "$ScriptDir\output" | Out-Null
}

# -----------------------------------------------------------------------------
# Build Docker image
# -----------------------------------------------------------------------------
Write-Host "Building Docker image..." -ForegroundColor Yellow
docker build -t proxmox-pxe-builder "$ScriptDir"
if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR: Docker build failed" -ForegroundColor Red
    exit 1
}

# -----------------------------------------------------------------------------
# Build docker run command with environment variables
# -----------------------------------------------------------------------------
$DockerEnvArgs = @()
$EnvKeys = @(
    "INPUT_DIR", "OUTPUT_DIR", "WORK_DIR", "TEMPLATES_DIR", "ANSWER_FILE",
    "ISO_PATTERN", "OUTPUT_KERNEL", "OUTPUT_INITRD",
    "FETCH_FROM", "ZSTD_LEVEL",
    "BOOT_SERVER_URL", "PVE_VERSION", "ASSETS_PATH", "MENUS_PATH"
)

foreach ($key in $EnvKeys) {
    if ($EnvVars.ContainsKey($key)) {
        $DockerEnvArgs += "-e"
        $DockerEnvArgs += "$key=$($EnvVars[$key])"
    }
}

# -----------------------------------------------------------------------------
# Run build
# -----------------------------------------------------------------------------
Write-Host "Running build..." -ForegroundColor Yellow
Write-Host ""

# Convert Windows paths to Docker-compatible format
$InputPath = "$ScriptDir\input".Replace('\', '/')
$OutputPath = "$ScriptDir\output".Replace('\', '/')
$TemplatesPath = "$ScriptDir\templates".Replace('\', '/')

$dockerArgs = @(
    "run", "--rm", "-t",
    "-v", "${InputPath}:/input:ro",
    "-v", "${OutputPath}:/output",
    "-v", "${TemplatesPath}:/templates:ro"
) + $DockerEnvArgs + @("proxmox-pxe-builder")

& docker @dockerArgs

if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "ERROR: Build failed" -ForegroundColor Red
    exit 1
}

# -----------------------------------------------------------------------------
# Done
# -----------------------------------------------------------------------------
Write-Host ""
Write-Host "=== Build complete! ===" -ForegroundColor Green
Write-Host "Output files are in: $ScriptDir\output\"
Write-Host ""
Get-ChildItem "$ScriptDir\output" | Format-Table Name, @{Label="Size"; Expression={
    if ($_.Length -gt 1GB) { "{0:N2} GB" -f ($_.Length / 1GB) }
    elseif ($_.Length -gt 1MB) { "{0:N2} MB" -f ($_.Length / 1MB) }
    else { "{0:N2} KB" -f ($_.Length / 1KB) }
}}, LastWriteTime
