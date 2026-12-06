# landchecker-api

The JSON API behind Landchecker: property listings (sale and rent), user accounts and watchlists, with live updates over WebSockets. The frontend, `landchecker-web`, calls it directly from the browser.

**Stack:** Rails 8.1 (API only), Ruby 3.3, PostgreSQL 17, Redis 7 (cache), JWT auth, ActionCable, RSpec, Swagger (rswag).

## Prerequisites

Docker with Compose. You don't need Ruby or Postgres installed.

## Initial setup

From the `landchecker-api` folder:

```bash
docker compose up --build -d   # build and start the API and the database
./scripts/migrate.sh           # create the databases and tables
./scripts/seed.sh              # load the sample data
```

On Windows PowerShell, use `.\scripts\migrate.ps1` and `.\scripts\seed.ps1`.

That's it:

- API: http://localhost:3000
- Swagger docs: http://localhost:3000/api-docs
- Health check: http://localhost:3000/up

Stop it with `docker compose down`. Add `-v` to delete the database too.

## Scripts

| Script | What it does |
| --- | --- |
| `scripts/migrate.sh` / `migrate.ps1` | Starts the database, runs pending migrations (`db:prepare` creates the databases first if they don't exist), restarts the API and prints the migration status. |
| `scripts/seed.sh` / `seed.ps1` | Loads the sample data from `db/seeds/`. Running it again creates no duplicates, and it only runs in development. |

The `.sh` scripts also work inside the container (`docker compose exec web bash`).

Run migrations again after pulling changes that add files to `db/migrate/`.

## Sample data

The seeds create 24 hand-written listings around Melbourne plus **5,000 generated ones** (42 suburbs, all types, sale and rent, most with photos), and two accounts, both using the password `password123`. Seeding takes under a minute.

For a different amount of generated listings, set `SEED_PROPERTIES` (`0` skips them). Re-running adds only what is missing:

```bash
docker compose run --rm -e SEED_PROPERTIES=20000 web bin/rails db:seed
```

Accounts:

| Email | Who |
| --- | --- |
| `jane@example.com` | A buyer with 3 saved properties |
| `john@example.com` | The agent who owns most of the listings |

## Configuration

Environment variables. Defaults are set in `docker-compose.yaml`.

| Variable | Default | Purpose |
| --- | --- | --- |
| `DB_HOST` | `db` | Postgres host |
| `POSTGRES_USER` / `POSTGRES_PASSWORD` | `landchecker-user` / `landchecker` | Database login |
| `CORS_ORIGINS` | `http://localhost:5173` | Browser origins allowed to call the API, comma separated |
| `REDIS_URL` | `redis://redis:6379/0` | Cache for listing searches and rate-limit counters. Without it: memory in development, the database (Solid Cache) in production |

From your machine, Postgres is on port **5433**. The databases are `landchecker_development` and `app_test`.

## API overview

All endpoints are documented and can be tried out in Swagger.

| Endpoint | Auth | Notes |
| --- | --- | --- |
| `POST /users` | – | Sign up. Returns the user; log in to get a token. |
| `POST /login`, `DELETE /logout` | – / token | Logging out revokes the token. |
| `GET/PATCH/DELETE /users/:id` | token | Your own account only. |
| `GET /properties` | optional | Search. Filters: `listing_type`, `property_type`, `min_rooms`, `min_price`, `max_price`, `q`, `suburb`. Also `sort` (`newest`, `price_asc`, `price_desc`), `page` and `per_page` (max 100). |
| `GET /properties/:id` | optional | One listing with its photos. |
| `POST/PATCH/DELETE /properties/:id` | token | The listing's owner only. |
| `GET/POST /watchlist_items`, `DELETE /watchlist_items/:id` | token | Your saved properties. |

- **Auth:** send `Authorization: Bearer <token>`. Tokens last 24 hours, and changing your password signs out your other devices. Login and sign-up are rate-limited and return 429 with a `Retry-After` header.
- **Lists** return `{ "data": [...], "meta": { "page", "per_page", "total", "total_pages" } }`.
- **Caching:** `GET /properties` and `GET /properties/:id` answers are kept in Redis for 10 minutes, per search and page. Any change to a listing or its photos clears them all at once, so a price change shows straight away. Responses carry an `ETag`: send it back as `If-None-Match` and an unchanged answer is a `304 Not Modified`.
- **Errors** always have the same shape: `{ "error": { "code", "message", "details"? } }`. `details` lists the problem with each field on a 422.

## WebSockets (ActionCable)

Connect to `ws://localhost:3000/cable`, adding `?token=<jwt>` to the address when logged in.

| Channel | Who | Sends |
| --- | --- | --- |
| `PropertyUpdatesChannel` | anyone | Changes to a listing's price, discount or status |
| `UserChannel` | logged in | Watchlist additions and removals, and a forced logout (logout elsewhere, password change, account deleted) |

## Tests and checks

```bash
docker compose run --rm web bundle exec rspec    # tests
docker compose run --rm web bin/rubocop          # lint
docker compose run --rm web bin/ci               # full local pipeline
```

After adding or changing an endpoint, update its request spec in `spec/requests/`, then regenerate the Swagger file:

```bash
docker compose run --rm web bundle exec rake rswag:specs:swaggerize
```
