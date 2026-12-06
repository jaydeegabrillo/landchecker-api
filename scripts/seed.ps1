# Loads the development sample data from db/seeds.rb. Safe to run again.
# Usage (from the landchecker-api folder):  .\scripts\seed.ps1

Set-Location (Split-Path $PSScriptRoot -Parent)

Write-Host "Starting the database..."
docker compose up -d --wait db
if ($LASTEXITCODE -ne 0) { Write-Error "Could not start the database."; exit 1 }

Write-Host "Seeding..."
docker compose run --rm web bin/rails db:seed
if ($LASTEXITCODE -ne 0) { Write-Error "Seeding failed. Have you run .\scripts\migrate.ps1 first?"; exit 1 }

Write-Host "Done."
