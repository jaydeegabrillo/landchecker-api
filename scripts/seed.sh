#!/usr/bin/env bash
# Loads the development sample data from db/seeds.rb. Safe to run again.
# Usage (from the landchecker-api folder):  ./scripts/seed.sh
#
# Works on your machine (through docker compose) or inside the web container.
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v docker > /dev/null; then
  echo "Inside the container: seeding..."
  bin/rails db:seed
  echo "Done."
  exit 0
fi

echo "Starting the database..."
docker compose up -d --wait db

echo "Seeding..."
docker compose run --rm web bin/rails db:seed
echo "Done."
