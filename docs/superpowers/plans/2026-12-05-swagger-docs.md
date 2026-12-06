# Swagger (OpenAPI) Documentation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Serve an interactive Swagger UI for `landchecker-api` whose OpenAPI document is generated from request specs, with `GET /up` documented as the first entry.

**Architecture:** `rswag` (api, ui, specs) on top of RSpec. Each endpoint has one request spec under `spec/requests/` that is both its test and its Swagger entry; `rake rswag:specs:swaggerize` writes `swagger/v1/swagger.yaml`, which is committed. The UI and the doc are mounted only in development and test. RSpec replaces Minitest, and CI fails when the committed doc is stale.

**Tech Stack:** Rails 8.1, Ruby 3.3, Postgres 17, Docker Compose, `rspec-rails` 8.1, `rswag-api`/`rswag-ui`/`rswag-specs` 2.17.

**Spec:** `docs/superpowers/specs/2026-12-05-swagger-docs-design.md`

## Global Constraints

- Everything runs through `docker compose` (no Ruby on the host). Prefix for one-off commands: `docker compose run --rm web <cmd>`. Gems are installed with `docker compose run --rm web bundle install` (writes `Gemfile.lock` through the `.:/app` mount).
- Gems: `rswag` 2.17, `rspec-rails` 8.1, all in `group :development, :test`.
- Swagger UI at `/api-docs`, mounted in development and test only (never production).
- The generated OpenAPI file is committed at `swagger/v1/swagger.yaml`.
- CI (`.github/workflows/ci.yml`) and `bin/ci` (`config/ci.rb`) run RSpec instead of `bin/rails test`, and fail when `swagger/` is stale.
- The Minitest `test/` folder is removed once RSpec is in place.
- No new endpoints (only `GET /up`), no auth, no changes to `landchecker-web`.
- The owner has no Ruby experience: explain each step and file in plain words when reporting.
- Do not commit or push unless the owner says so. The "Commit" steps are checkpoints to run only on their go-ahead. Commit messages end with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.

## Review Focus

Each line below has its test or check in the task named in brackets.

1. Docs must not be exposed in production: `bin/rails routes` under `RAILS_ENV=production` shows no `/api-docs` and does not crash on the missing gems. [Task 1]
2. `GET /up` failing (it returns 500 for load balancers) is documented next to the 200, with the `down` body. [Task 1]
3. "Try it out" in Swagger UI needs a correct server URL: the generated doc lists `http://localhost:3000`. [Task 1]
4. Docs drift: a changed spec without a regenerated `swagger/v1/swagger.yaml` must fail CI. [Task 2]
5. RSpec must pass on a fresh database with no app tables (no migrations exist yet), as CI does with `db:test:prepare`. [Task 2]

---

### Task 1: rswag + RSpec serving Swagger UI with `GET /up` documented

**Files:**
- Modify: `Gemfile` (dev/test group), `Gemfile.lock` (generated), `config/routes.rb`
- Create (by generators, then adjusted): `.rspec`, `spec/spec_helper.rb`, `spec/rails_helper.rb`, `spec/swagger_helper.rb`, `config/initializers/rswag_api.rb`, `config/initializers/rswag_ui.rb`
- Create: `spec/requests/health_spec.rb`, `spec/requests/api_docs_spec.rb`, `swagger/v1/swagger.yaml` (generated)

**Interfaces:**
- Produces: `require "swagger_helper"` at the top of every request spec that documents an endpoint; `docker compose run --rm web bundle exec rake rswag:specs:swaggerize` regenerates `swagger/v1/swagger.yaml`; Swagger UI at `/api-docs`; the doc at `/api-docs/v1/swagger.yaml`. Task 2 and `CLAUDE.md` rely on these exact names and paths.

- [ ] **Step 1: Write the failing specs**

`spec/requests/health_spec.rb` (the template for every later endpoint), using `require "swagger_helper"`:
- `path "/up"` → `get "Health check"`, `tags "Health"`, `produces "application/json"`.
- `response "200", "app is up"`: schema object requiring `status` (string, enum `["up"]`) and `timestamp` (string, `format: "date-time"`); `run_test!` asserts `JSON.parse(response.body)["status"] == "up"`.
- `response "500", "app is down"`: same schema with `status` enum `["down"]`; a `before` block makes `Rails::HealthController#render_up` raise (`allow_any_instance_of(...).to receive(:render_up).and_raise(StandardError)`); `run_test!` asserts status `"down"`.

`spec/requests/api_docs_spec.rb` (plain request spec, no rswag DSL), three examples:
- `GET /api-docs/v1/swagger.yaml` responds 200 and `YAML.safe_load(response.body)["paths"]` has key `"/up"`.
- The same document has `servers.first["url"] == "http://localhost:3000"`.
- `GET /api-docs/index.html` responds 200 (Swagger UI page).

- [ ] **Step 2: Run to verify failure**

Run: `docker compose run --rm web bundle exec rspec`
Expected: fails because RSpec/rswag are not installed (`rspec: command not found` or `cannot load such file -- swagger_helper`).

- [ ] **Step 3: Install the gems and generators**

Add `rspec-rails ~> 8.1`, `rswag-api ~> 2.17`, `rswag-ui ~> 2.17`, `rswag-specs ~> 2.17` to the existing `group :development, :test` block in `Gemfile`. Run `docker compose run --rm web bundle install`, then `docker compose run --rm web bin/rails generate rspec:install` and `docker compose run --rm web bin/rails generate rswag:install`. Keep the generator-produced setting names as they are.

- [ ] **Step 4: Configure the OpenAPI header and the mounts**

In `spec/swagger_helper.rb`: one spec file `v1/swagger.yaml`, OpenAPI `3.0.1`, `info` title `"Landchecker API"` and version `"v1"`, `servers` with one entry `url: "http://localhost:3000"` described as local development, YAML output. In `config/routes.rb`: the two rswag mounts at `/api-docs` (UI and API engines) sit inside `if Rails.env.local?`, so they are absent in production.

- [ ] **Step 5: Generate the doc and run the suite**

Run: `docker compose run --rm web bundle exec rake rswag:specs:swaggerize`, then `docker compose run --rm web bundle exec rspec`
Expected: `swagger/v1/swagger.yaml` exists with `/up` having 200 and 500 responses; all examples pass (5 examples, 0 failures).

- [ ] **Step 6: Check production does not expose the docs**

Run: `docker compose run --rm -e RAILS_ENV=production -e SECRET_KEY_BASE_DUMMY=1 web bin/rails routes`
Expected: exits 0, lists `/up`, and has no line containing `api-docs`.

- [ ] **Step 7: Lint**

Run: `docker compose run --rm web bin/rubocop -a`, then `docker compose run --rm web bin/rubocop`
Expected: no offenses. The omakase style wants spaces inside array brackets, which the generated files lack; autocorrect fixes that.

- [ ] **Step 8: See it working**

Run: `docker compose restart web`, then open http://localhost:3000/api-docs.
Expected: Swagger UI shows `GET /up` under "Health" with 200 and 500 responses.

- [ ] **Step 9: Commit (only on the owner's go-ahead)**

```bash
git add Gemfile Gemfile.lock config .rspec spec swagger
git commit -m "feat: add Swagger docs with rswag and RSpec"
```

---

### Task 2: Make RSpec the project's workflow (CI, `bin/ci`, repo rules)

**Files:**
- Modify: `.github/workflows/ci.yml` (test job, line 90 and a new step after it), `config/ci.rb`
- Delete: `test/` (Minitest scaffolding: `test_helper.rb` and the empty `.keep` folders)
- Create: `CLAUDE.md`

**Interfaces:**
- Consumes: the `swaggerize` rake command and `swagger/v1/swagger.yaml` from Task 1.
- Produces: `bin/ci` and the GitHub workflow both run RSpec and the Swagger drift check.

- [ ] **Step 1: Remove Minitest and switch the runners**

Delete `test/`. In `config/ci.rb`, replace the `"Tests: Rails"` step (`bin/rails test`) with `step "Tests: RSpec", "bundle exec rspec"`, and add a step named `"Docs: Swagger up to date"` that runs the swaggerize rake task and then `git diff --exit-code -- swagger/`. In `.github/workflows/ci.yml`, change the "Run tests" command from `bin/rails db:test:prepare test` to `bin/rails db:test:prepare` followed by `bundle exec rspec`, and add a step "Check Swagger docs are up to date" with the same swaggerize + `git diff --exit-code -- swagger/` commands, using the same `env` block as the test step.

- [ ] **Step 2: Run the full local pipeline**

Run: `docker compose run --rm web bin/ci`
Expected: every step passes, including "Tests: RSpec" and "Docs: Swagger up to date". This also covers Review Focus 5, since `bin/setup` prepares the database from scratch. Note: `bin/setup` clears `log/` and `tmp/`, which is harmless.

- [ ] **Step 3: Prove the drift check fails when the doc is stale**

Stage the generated doc so `git diff` can see it: `git add swagger/v1/swagger.yaml`. Temporarily change the `get "Health check"` summary in `spec/requests/health_spec.rb` to `get "Health check (edited)"`, run the swaggerize task, then `git diff --exit-code -- swagger/`.
Expected: the diff command exits 1 and shows the changed summary. Revert the edit, re-run swaggerize, and confirm `git diff --exit-code -- swagger/` exits 0.

- [ ] **Step 4: Write `CLAUDE.md` at the repo root**

Content (plain, short):
- The rule, in the owner's words: every API endpoint created or changed must be added to Swagger in the same piece of work; an undocumented endpoint is not done.
- The recipe: add a request spec under `spec/requests/` that starts with `require "swagger_helper"` (copy `spec/requests/health_spec.rb`), run `docker compose run --rm web bundle exec rake rswag:specs:swaggerize`, and commit the updated `swagger/v1/swagger.yaml`.
- All commands run through `docker compose`; RSpec is the only test framework; the owner has no Ruby experience, so explain steps plainly.

- [ ] **Step 5: Commit (only on the owner's go-ahead)**

```bash
git add .github config/ci.rb CLAUDE.md test
git commit -m "ci: run RSpec and check Swagger docs are current"
```
