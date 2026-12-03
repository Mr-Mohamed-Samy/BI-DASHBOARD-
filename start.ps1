
$ErrorActionPreference = "Stop"

# Configuration
$pgContainer = "postgres"
$metabaseContainer = "metabase2"
$backupDir = Join-Path $PSScriptRoot "backups"
$pgBackup = Join-Path $backupDir "postgres.dump"
$metabaseBackup = Join-Path $backupDir "metabase-data"
$marker = Join-Path $PSScriptRoot ".restore-complete"

# Check Docker
docker info | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "Docker Desktop is not running."
}

# Check backups
if (!(Test-Path $pgBackup)) {
    throw "Missing PostgreSQL backup: $pgBackup"
}

if (!(Test-Path $metabaseBackup)) {
    throw "Missing Metabase backup: $metabaseBackup"
}

# Start normally if already restored
if (Test-Path $marker) {
    Write-Host "Project already restored. Starting services..."
    docker compose up -d
    exit $LASTEXITCODE
}

Write-Host "Starting PostgreSQL..."
docker compose up -d postgres
if ($LASTEXITCODE -ne 0) { throw "Could not start PostgreSQL." }

# Wait for PostgreSQL
$pgUser = docker exec $pgContainer printenv POSTGRES_USER
$pgDb = docker exec $pgContainer printenv POSTGRES_DB

if (!$pgUser -or !$pgDb) {
    throw "Could not read PostgreSQL configuration."
}

Write-Host "Waiting for PostgreSQL..."
$ready = $false

for ($i = 0; $i -lt 30; $i++) {
    docker exec $pgContainer pg_isready -U $pgUser -d $pgDb 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) {
        $ready = $true
        break
    }
    Start-Sleep -Seconds 2
}

if (!$ready) {
    throw "PostgreSQL did not become ready."
}

# Restore PostgreSQL
Write-Host "Restoring PostgreSQL data..."

docker cp $pgBackup "${pgContainer}:/tmp/postgres.dump"
if ($LASTEXITCODE -ne 0) { throw "Could not copy PostgreSQL backup." }

docker exec $pgContainer pg_restore `
    -U $pgUser `
    -d $pgDb `
    --clean `
    --if-exists `
    --no-owner `
    --no-privileges `
    /tmp/postgres.dump

if ($LASTEXITCODE -ne 0) {
    throw "PostgreSQL restoration failed. Check the errors above."
}

# Initialize Metabase container and its volume
Write-Host "Preparing Metabase..."
docker compose up -d metabase
if ($LASTEXITCODE -ne 0) { throw "Could not start Metabase." }

Start-Sleep -Seconds 15

docker compose stop metabase
if ($LASTEXITCODE -ne 0) { throw "Could not stop Metabase." }

# Restore Metabase application data
Write-Host "Restoring Metabase dashboards and settings..."

docker cp "$metabaseBackup/." "${metabaseContainer}:/metabase-data/"
if ($LASTEXITCODE -ne 0) { throw "Could not copy Metabase backup." }

# Start everything
Write-Host "Starting all services..."
docker compose up -d
if ($LASTEXITCODE -ne 0) { throw "Could not start all services." }

# Mark restoration complete
New-Item -ItemType File -Path $marker -Force | Out-Null

Write-Host ""
Write-Host "SUCCESS! BI project restored."
Write-Host "Metabase: http://localhost:3000"
Write-Host "pgAdmin:  http://localhost:5050"