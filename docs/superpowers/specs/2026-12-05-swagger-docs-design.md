# landchecker-api: Swagger (OpenAPI) documentation (design)

Date: 2026-12-05
Status: approved (approach A, confirmed by the owner)
Size: small change

## Intent and why

`landchecker-api` is the Rails backend for a property listings product. A
separate repo, `landchecker-web`, calls it directly from the browser. The owner
wants every API endpoint documented in Swagger so the docs act as the contract
between the two repos.

Standing rule from the owner: every endpoint created or changed from now on is
added to Swagger in the same piece of work. An undocumented endpoint is not done.

## Goals

- Interactive Swagger UI at `/api-docs`, backed by an OpenAPI document.
- Docs are produced from request specs that call the real endpoints, so docs and
  behaviour cannot drift apart.
- `GET /up` documented as the first entry and as the template for later ones.
- The standing rule written into the repo so it holds for any session.

## Non-goals

- No new endpoints (only `GET /up` exists today).
- No authentication, versioned routes, or production exposure of the docs.
- No changes to `landchecker-web`.

## Anti-goals

- Docs that only stay accurate if someone remembers to edit a file by hand.
- Two test frameworks living side by side in one repo.
- Anything that works only with Ruby installed on the host (everything runs in
  Docker).

## Constraints

- Rails 8.1, Ruby 3.3, Postgres 17, all in Docker (`docker compose`).
- The owner has no Ruby experience, so steps and file purposes need plain
  explanations.
- No tests exist yet, so switching test framework has no migration cost.
- CI (`.github/workflows/ci.yml`) and `config/ci.rb` currently run
  `bin/rails test`.

## Approaches

| | Description | Trade-off |
|---|---|---|
| **A (chosen)** | `rswag` with RSpec: each endpoint has one spec that is both its test and its Swagger entry | Docs are verified against real responses. Replaces Minitest with RSpec (free today). CI must change |
| B | `rswag-api` + `rswag-ui` with a hand-written YAML, keep Minitest | Simplest, but docs drift unless someone remembers to edit them |
| C | `oas_rails`, docs written inside controllers | Less widely used, and docs can still drift |

The owner chose A.

## Decisions

Decided with the owner:
- Approach A (`rswag` + RSpec, replacing Minitest).
- A short `CLAUDE.md` in the repo stating the Swagger rule.

My calls (owner can overrule):
- `rswag` 2.17 and `rspec-rails` 8.1, the current releases.
- Swagger UI mounted at `/api-docs` in development and test only; production
  exposure is a later decision.
- The generated OpenAPI file is committed (conventionally `swagger/v1/swagger.yaml`)
  so reviewers and `landchecker-web` can read it without running the app.
- CI and `bin/ci` change from `bin/rails test` to RSpec, and CI gains a step
  that regenerates the OpenAPI file and fails if it differs from the committed
  copy.
- The unused Minitest `test/` folder is removed once RSpec is in place.
- Gems are installed by rebuilding the Docker image; all commands run through
  `docker compose`.

## Done means

- `docker compose up` serves Swagger UI at http://localhost:3000/api-docs
  showing `GET /up`.
- The RSpec suite passes inside the container, and the `/up` spec produces the
  entry shown in the UI.
- `bin/ci` and the GitHub workflow run RSpec instead of Minitest.
- `CLAUDE.md` states the Swagger rule.

## Left to the builder

Exact file layout under `spec/` and `swagger/`, RSpec and rswag helper
configuration, the title and description in the OpenAPI header, and RuboCop
adjustments the new files need.
