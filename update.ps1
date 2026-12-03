# Update Metabase from the latest repository backup

$ErrorActionPreference = "Stop"

# Configuration
$metabaseContainer = "metabase2"
$backupDir = Join-Path $PSScriptRoot "backups\metabase-data"
$localBackupRoot = Join-Path $env:LOCALAPPDATA "BI-DASHBOARD\metabase-backups"

# Check Docker
docker info | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "Docker Desktop is not running."
}

# Check repository backup
$databaseFile = Join-Path $backupDir "metabase.db\metabase.db.mv.db"

if (!(Test-Path $databaseFile)) {
    throw "Metabase backup is missing or incomplete: $databaseFile"
}

# Check existing Metabase container
$container = docker inspect $metabaseContainer 2>$null
if ($LASTEXITCODE -ne 0) {
    throw "Metabase container not found. Run start.ps1 first."
}

Write-Host "Preparing Metabase update..."

# Create a safety backup location
$timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
$safetyBackup = Join-Path $localBackupRoot $timestamp

New-Item -ItemType Directory -Path $safetyBackup -Force | Out-Null

# Stop Metabase
Write-Host "Stopping Metabase..."
docker compose stop metabase
if ($LASTEXITCODE -ne 0) {
    throw "Could not stop Metabase."
}

# Backup current Metabase data
Write-Host "Backing up current Metabase data..."
docker cp "${metabaseContainer}:/metabase-data/." $safetyBackup
if ($LASTEXITCODE -ne 0) {
    throw "Could not create safety backup. Existing data has not been replaced."
}

# Clear the existing Metabase volume
Write-Host "Preparing Metabase data volume..."
docker compose run --rm --no-deps --entrypoint sh metabase -c 'find /metabase-data -mindepth 1 -maxdepth 1 -exec rm -rf {} +'

if ($LASTEXITCODE -ne 0) {
    throw "Could not clear Metabase data volume."
}

# Restore the latest repository backup
Write-Host "Restoring latest Metabase backup..."
docker cp "$backupDir/." "${metabaseContainer}:/metabase-data/"

if ($LASTEXITCODE -ne 0) {
    throw "Could not copy the latest Metabase backup."
}

# Start Metabase
Write-Host "Starting Metabase..."
docker compose up -d metabase

if ($LASTEXITCODE -ne 0) {
    throw "Could not start Metabase."
}

Write-Host ""
Write-Host "SUCCESS! Metabase has been updated."
Write-Host "Previous data backup: $safetyBackup"
Write-Host "Metabase: http://localhost:3000"
Write-Host ""
Write-Host "PostgreSQL and pgAdmin volumes were not modified."