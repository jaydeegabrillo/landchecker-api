#!/usr/bin/env bash
# Runs pending database migrations.
# Usage (from the landchecker-api folder):  ./scripts/migrate.sh
#
# Works in two places:
#   - on your machine (Mac/Linux/Git Bash): drives the containers with docker compose
#     and restarts the API afterwards so it sees the new tables
#   - inside the web container (docker compose exec web bash): runs Rails directly
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v docker > /dev/null; then
  echo "Inside the container: running migrations..."
  bin/rails db:prepare
  bin/rails db:migrate:status
  echo "Done. Restart the API from your machine so it sees the changes: docker compose restart web"
  exit 0
fi

echo "Starting the database..."
docker compose up -d --wait db

echo "Running migrations..."
docker compose run --rm web bin/rails db:prepare

echo "Restarting the API so it picks up the changes..."
docker compose restart web

docker compose run --rm web bin/rails db:migrate:status
echo "Done."
