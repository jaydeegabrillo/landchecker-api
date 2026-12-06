# Runs pending database migrations, then restarts the API so it sees the new tables.
# Usage (from the landchecker-api folder):  .\scripts\migrate.ps1

Set-Location (Split-Path $PSScriptRoot -Parent)

Write-Host "Starting the database..."
docker compose up -d --wait db
if ($LASTEXITCODE -ne 0) { Write-Error "Could not start the database."; exit 1 }

Write-Host "Running migrations..."
docker compose run --rm web bin/rails db:prepare
if ($LASTEXITCODE -ne 0) { Write-Error "Migrations failed."; exit 1 }

Write-Host "Restarting the API so it picks up the changes..."
docker compose restart web
if ($LASTEXITCODE -ne 0) { Write-Error "Could not restart the API."; exit 1 }

docker compose run --rm web bin/rails db:migrate:status
Write-Host "Done."
