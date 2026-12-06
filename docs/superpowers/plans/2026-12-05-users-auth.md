# Users, JWT Login/Logout and Websocket Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Users CRUD (self-service), JWT login and logout with real revocation, an authenticated ActionCable websocket, one JSON error format, and CORS, all tested and documented in Swagger.

**Architecture:** `AuthToken` service issues and verifies HS256 JWTs and checks a `revoked_tokens` table. `ApplicationController` is private by default (`authenticate!`); `ErrorRendering` renders every error in one shape. The websocket `Connection` authenticates with the same `AuthToken`. Request specs use rswag, so each is also its Swagger entry.

**Tech Stack:** Rails 8.1 API, Ruby 3.3, Postgres 17, Docker Compose, RSpec + rswag 2.17, `bcrypt` ~> 3.1, `jwt` ~> 3.3, `rack-cors` ~> 3.0.

**Spec:** `docs/superpowers/specs/2026-12-05-users-auth-design.md`

## Global Constraints

- Everything runs through Docker: `docker compose run --rm web <cmd>`; install gems with `docker compose run --rm web bundle install`; restart the server with `docker compose restart web` after gem or initializer changes.
- RSpec only. Every endpoint gets an rswag request spec; regenerate with `docker compose run --rm web bundle exec rake rswag:specs:swaggerize` and keep `swagger/v1/swagger.yaml` up to date (CI fails otherwise). `bin/rubocop` must be clean.
- Token: HS256 pinned on decode; key derived from `secret_key_base`; 24-hour expiry; claims `sub`, `jti`, `iat`, `exp`.
- Error body: `{ "error": { "code", "message", "details" } }`, `details` only for 422. Codes: `bad_request`, `unauthenticated`, `invalid_token`, `token_expired`, `invalid_credentials`, `forbidden`, `not_found`, `validation_failed`, `internal_error`. 401s carry `WWW-Authenticate: Bearer`.
- User JSON is exactly `id`, `email`, `name`, `created_at`, `updated_at`. No password or `password_digest` in any response or log.
- Routes unversioned. Only `PATCH` (no `PUT`) for user update. No `GET /users` list, no admin, no `/me`.
- No new gems beyond `bcrypt`, `jwt`, `rack-cors`. Do not touch `image_processing` or `landchecker-web`.
- Do not commit or push unless the owner says so; "Commit" steps are checkpoints for their go-ahead. Commit messages end with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.
- The owner has no Ruby experience: explain in plain words when reporting.

## Review Focus

Each line has its test in the task named in brackets.

1. The websocket token travels in the URL; the raw token must not appear in `log/development.log`. [Task 6]
2. Changing or creating an email that collides (including the unique-index race) is a 422 `validation_failed`, never a 500. [Task 3]
3. Odd `Authorization` headers (`Bearer` with no token, `Basic ...`, `Bearer a b`, lowercase `bearer <valid>`) give 401, or 200 only for the lowercase valid one, never 500. [Task 4]
4. Login with a non-string `email`/`password` (JSON object or array) or a missing one is 400, never 500 or a 200. [Task 5]
5. Odd ids (`/users/abc`, `/users/0`, a nonexistent id) and over-long passwords (more than 72 bytes) give 403 and 422, never 500; a blank `password` on update is a 422, not silently ignored. [Tasks 1 and 4]

---

### Task 1: `User` model

**Files:**
- Modify: `Gemfile` (add `gem "bcrypt", "~> 3.1"`), `Gemfile.lock`, `db/schema.rb` (generated)
- Create: `db/migrate/<timestamp>_create_users.rb`, `app/models/user.rb`, `spec/models/user_spec.rb`

**Interfaces:**
- Produces: `User` with `has_secure_password`; `User.authenticate_by(email:, password:) -> User | nil`; `user.as_json` returns only `id, email, name, created_at, updated_at`. Table `users`: `email` string null:false with unique index, `name` string null:false, `password_digest` string null:false, timestamps.

- [ ] **Step 1: Write the failing model spec** (`spec/models/user_spec.rb`), examples: valid with email, name and an 8+ character password; `email` is stripped and lowercased (`"  Jane@Example.COM "` → `"jane@example.com"`); invalid email format rejected; duplicate email differing only by case rejected; blank name rejected; name over 100 characters rejected; password under 8 characters rejected; password over 72 bytes rejected (error, not exception); `User.authenticate_by` returns the user for the right password (also with differently-cased email) and `nil` for a wrong one; `as_json` keys equal exactly the five public attributes (no `password_digest`).
- [ ] **Step 2: Run to verify failure:** `docker compose run --rm web bundle exec rspec spec/models/user_spec.rb`. Expected: fails with `uninitialized constant User`.
- [ ] **Step 3: Implement** the gem, `bin/rails generate migration CreateUsers` (columns above), `docker compose run --rm web bin/rails db:migrate`, and `User` in `app/models/user.rb`: `has_secure_password`, `normalizes :email` (strip + downcase), validations as the spec examples state (`URI::MailTo::EMAIL_REGEXP` for format, `length: { minimum: 8 }` on password with `allow_nil: true`), `as_json` limited to the public attributes.
- [ ] **Step 4: Run to verify pass:** same command. Expected: all examples pass.
- [ ] **Step 5: Commit (only on the owner's go-ahead):** `git add Gemfile Gemfile.lock db app/models/user.rb spec/models && git commit -m "feat: add User model"`

---

### Task 2: `AuthToken` service and `RevokedToken`

**Files:**
- Modify: `Gemfile` (add `gem "jwt", "~> 3.3"`), `Gemfile.lock`, `db/schema.rb`
- Create: `db/migrate/<timestamp>_create_revoked_tokens.rb`, `app/models/revoked_token.rb`, `app/services/auth_token.rb`, `spec/services/auth_token_spec.rb`

**Interfaces:**
- Consumes: `User` from Task 1.
- Produces:
  - `AuthToken::Issued = Struct.new(:token, :jti, :expires_at)`; `AuthToken.issue(user) -> AuthToken::Issued`.
  - `AuthToken::Claims = Struct.new(:user, :jti, :expires_at)`; `AuthToken.authenticate(token) -> AuthToken::Claims`.
  - `AuthToken::Error < StandardError` with subclasses `AuthToken::Expired` and `AuthToken::Invalid`; each responds to `#code` (`"token_expired"` / `"invalid_token"`).
  - `AuthToken.revoke(claims) -> void` (stores the `jti` until `expires_at`, idempotent, deletes rows already expired).
  - `RevokedToken` table: `jti` string null:false unique, `expires_at` datetime null:false indexed.

- [ ] **Step 1: Write the failing spec** (`spec/services/auth_token_spec.rb`), examples: `issue` then `authenticate` round-trips to the same user and `jti`; `expires_at` is 24 hours after issue (use `travel_to`); a token 25 hours later raises `Expired`; a token with a tampered payload raises `Invalid`; a token signed with another key raises `Invalid`; a hand-built unsigned `alg: none` token for a real user raises `Invalid`; `nil`, `""` and `"garbage"` raise `Invalid`; a revoked token raises `Invalid`; a token whose user was deleted raises `Invalid`; revoking the same token twice does not raise; `revoke` deletes revoked rows whose `expires_at` is in the past.
- [ ] **Step 2: Run to verify failure:** `docker compose run --rm web bundle exec rspec spec/services/auth_token_spec.rb`. Expected: fails with `uninitialized constant AuthToken`.
- [ ] **Step 3: Implement** the gem, the migration (`db:migrate`), `RevokedToken`, and `AuthToken` in `app/services/auth_token.rb` (decode with `algorithm: "HS256"` pinned; key from `Rails.application.key_generator.generate_key("auth-token", 32)`; map `JWT::ExpiredSignature` to `Expired` and every other `JWT::DecodeError`, a missing or revoked `jti`, and a missing user to `Invalid`).
- [ ] **Step 4: Run to verify pass:** same command. Expected: all examples pass.
- [ ] **Step 5: Commit (only on the owner's go-ahead):** `git add Gemfile Gemfile.lock db app/models/revoked_token.rb app/services spec/services && git commit -m "feat: add JWT AuthToken with revocation"`

---

### Task 3: Error format and sign-up (`POST /users`)

**Files:**
- Modify: `app/controllers/application_controller.rb`, `config/application.rb` (`config.exceptions_app`), `config/routes.rb` (`resources :users, only: %i[create]`), `spec/swagger_helper.rb` (components)
- Create: `app/controllers/concerns/error_rendering.rb`, `app/controllers/errors_controller.rb`, `app/controllers/users_controller.rb`, `spec/requests/users_spec.rb`, `spec/requests/errors_spec.rb`

**Interfaces:**
- Consumes: `User` (Task 1).
- Produces: `ErrorRendering#render_error(status:, code:, message:, details: nil)` included in `ApplicationController`; `ApplicationController` uses `wrap_parameters false`; `rescue_from` for `ActionController::ParameterMissing` (400 `bad_request`) and `ActiveRecord::RecordInvalid` (422 `validation_failed`, `details` = `errors.to_hash`). `ErrorsController#show` is the `exceptions_app` (status from `request.path_info`; 404 `not_found`, 400 `bad_request`, 5xx `internal_error`, never exposes exception text). OpenAPI components `schemas/user`, `schemas/error`, `schemas/validation_error`, and `securitySchemes/bearerAuth` (http, bearer, JWT) in `spec/swagger_helper.rb`.

- [ ] **Step 1: Write the failing specs.** `spec/requests/users_spec.rb` (rswag, `path "/users"` → `post`, tag `Users`, body `{ user: { email, name, password } }`): `201` returns a body matching the `user` schema with no `password` or `password_digest` key; `422` for blank name, short password and bad email with `error.details` keys `name`, `password`, `email`; `422` for an existing email in different case; `422` (not 500) when `User#save!` raises `ActiveRecord::RecordNotUnique` (stubbed race); `400 bad_request` when the body has no `user` key, and when a flat body `{ email:, name:, password: }` is sent. `spec/requests/errors_spec.rb` (plain): `GET /nope` is 404 with `error.code == "not_found"` and a JSON content type; `POST /users` with the raw body `{bad` and `Content-Type: application/json` is 400 with `error.code == "bad_request"`; calling `Rails.application.config.exceptions_app` with an env for `/500` returns JSON `internal_error` that contains no exception message.
- [ ] **Step 2: Run to verify failure:** `docker compose run --rm web bundle exec rspec spec/requests/users_spec.rb spec/requests/errors_spec.rb`. Expected: routing errors / uninitialized `ErrorsController`.
- [ ] **Step 3: Implement** the files above. `UsersController#create` is public (`authenticate!` does not exist yet; this task must not depend on it) and uses `params.expect(user: [ :email, :name, :password ])` with `User#save!`; map `ActiveRecord::RecordNotUnique` in this controller to the same 422 shape with `email: ["has already been taken"]`.
- [ ] **Step 4: Run to verify pass:** same command. Expected: all examples pass.
- [ ] **Step 5: Regenerate Swagger and lint:** `docker compose run --rm web bundle exec rake rswag:specs:swaggerize`, then `docker compose run --rm web bin/rubocop -a`. Expected: `POST /users` appears in `swagger/v1/swagger.yaml`; no RuboCop offenses.
- [ ] **Step 6: Commit (only on the owner's go-ahead):** `git add app config spec swagger && git commit -m "feat: add error format and user sign-up"`

---

### Task 4: Authentication and `GET/PATCH/DELETE /users/:id`

**Files:**
- Modify: `app/controllers/application_controller.rb`, `app/controllers/concerns/error_rendering.rb`, `app/controllers/users_controller.rb`, `config/routes.rb` (`resources :users, only: %i[create show destroy]` plus `patch "users/:id", to: "users#update"`), `spec/rails_helper.rb` (load `spec/support/**/*.rb`), `spec/requests/users_spec.rb`
- Create: `app/controllers/concerns/authentication.rb`, `spec/support/auth_helpers.rb`

**Interfaces:**
- Consumes: `AuthToken.issue/authenticate` (Task 2), `ErrorRendering` (Task 3).
- Produces: `Authentication` concern in `ApplicationController`: `before_action :authenticate!` on every action unless skipped (`UsersController#create` skips it); `current_user -> User`; `current_claims -> AuthToken::Claims`; `authorize_self!` raising `ErrorRendering::Forbidden` (403 `forbidden`) when `params[:id].to_s != current_user.id.to_s`. A missing header is 401 `unauthenticated`; an `AuthToken::Error` renders 401 using the exception's own `code`; 401s set `WWW-Authenticate: Bearer`. Spec helper `auth_headers_for(user) -> { "Authorization" => "Bearer <token>" }`.

- [ ] **Step 1: Write the failing specs** in `spec/requests/users_spec.rb` (rswag, each private operation with `security [ { bearerAuth: [] } ]`, path parameter `id`): `GET /users/{id}`: 200 for self matching the `user` schema; 401 `unauthenticated` with no header (and `WWW-Authenticate: Bearer` present); 401 `invalid_token` for garbage; 401 `token_expired` for a token used after 25 hours (`travel_to`); 401 `invalid_token` for a revoked token; 403 `forbidden` for another user's id, for a nonexistent id (`999999`), for `0`, and for `abc`, with identical bodies for the existing-other and nonexistent cases; header cases `Bearer` alone, `Basic xyz`, `Bearer a b` are 401 and lowercase `bearer <valid token>` is 200. `PATCH /users/{id}`: 200 updates `name`; 422 for an invalid email, for an email owned by another user (case-insensitive), for `password` shorter than 8 or longer than 72 bytes, and for `password: ""`; a password change makes `User.authenticate_by` succeed for the new and fail for the old password; 403 for another id; 401 without a token. `DELETE /users/{id}`: 204, the row is gone, and the same token then gets 401 `invalid_token`; 403 for another id; 401 without a token.
- [ ] **Step 2: Run to verify failure:** `docker compose run --rm web bundle exec rspec spec/requests/users_spec.rb`. Expected: new examples fail with routing errors / missing `auth_headers_for`.
- [ ] **Step 3: Implement** the concern, the controller actions (`show`, `update` with `params.expect(user: [ :email, :name, :password ])`, `destroy`), the route changes, and the spec helper. Treat a present-but-blank `password` on update as a validation error on `password`. Parse the header with a case-insensitive `Bearer` scheme and exactly one token.
- [ ] **Step 4: Run to verify pass:** same command. Expected: all examples pass.
- [ ] **Step 5: Regenerate Swagger and lint:** same commands as Task 3 Step 5. Expected: the three new operations appear with the Bearer security scheme; no RuboCop offenses.
- [ ] **Step 6: Commit (only on the owner's go-ahead):** `git add app config spec swagger && git commit -m "feat: add authentication and user show, update, delete"`

---

### Task 5: Login and logout

**Files:**
- Modify: `config/routes.rb` (`post "login" => "sessions#create"`, `delete "logout" => "sessions#destroy"`)
- Create: `app/controllers/sessions_controller.rb`, `spec/requests/sessions_spec.rb`

**Interfaces:**
- Consumes: `User.authenticate_by` (Task 1), `AuthToken.issue/revoke` and `current_claims` (Tasks 2 and 4), `ErrorRendering` (Task 3).
- Produces: `POST /login` body `{ "email", "password" }` flat; 200 `{ token, token_type: "Bearer", expires_at (ISO 8601), user }`. `DELETE /logout` revokes `current_claims` and returns 204. OpenAPI components `schemas/login_response`.

- [ ] **Step 1: Write the failing spec** (`spec/requests/sessions_spec.rb`, rswag): `POST /login`: 200 returns a body matching `login_response` whose token authenticates `GET /users/:id` (also with a differently-cased, space-padded email); 401 `invalid_credentials` for a wrong password; 401 for an unknown email with a body identical to the wrong-password body; 400 `bad_request` when `email` or `password` is missing, and when `email` is a JSON object or array. `DELETE /logout` (security Bearer): 204; the same token then gets 401 `invalid_token` on `GET /users/:id`; logging out twice gives 204 then 401; a second token issued to the same user still works after the first is logged out; 401 `unauthenticated` without a token.
- [ ] **Step 2: Run to verify failure:** `docker compose run --rm web bundle exec rspec spec/requests/sessions_spec.rb`. Expected: routing errors.
- [ ] **Step 3: Implement** `SessionsController` (`create` skips `authenticate!`; read `email` and `password` with `params.expect(:email, :password)` so non-scalars are 400; always 401 `invalid_credentials` with one generic message when `authenticate_by` returns nil) and the routes.
- [ ] **Step 4: Run to verify pass:** same command. Expected: all examples pass.
- [ ] **Step 5: Regenerate Swagger and lint:** same commands as Task 3 Step 5. Expected: `POST /login` and `DELETE /logout` appear; no offenses.
- [ ] **Step 6: Commit (only on the owner's go-ahead):** `git add app config spec swagger && git commit -m "feat: add login and logout"`

---

### Task 6: Websocket (ActionCable)

**Files:**
- Modify: `app/controllers/sessions_controller.rb` and `app/controllers/users_controller.rb` (disconnect sockets), `spec/swagger_helper.rb` (`info.description` documents the websocket), `spec/requests/sessions_spec.rb`, `spec/requests/users_spec.rb`
- Create: `app/channels/application_cable/connection.rb`, `app/channels/application_cable/channel.rb`, `app/channels/user_channel.rb`, `spec/channels/connection_spec.rb`, `spec/channels/user_channel_spec.rb`

**Interfaces:**
- Consumes: `AuthToken.authenticate` (Task 2).
- Produces: `ApplicationCable::Connection` with `identified_by :current_user`, reading the token from `params[:token]` or an `Authorization: Bearer` header and calling `reject_unauthorized_connection` on any `AuthToken::Error`; `UserChannel` (`stream_for current_user`); `ApplicationCable::Connection.disconnect(user)` which runs `ActionCable.server.remote_connections.where(current_user: user).disconnect`, called by logout and by account deletion.

- [ ] **Step 1: Write the failing specs.** `spec/channels/connection_spec.rb`: connecting with `?token=<valid>` identifies `current_user`; the `Authorization: Bearer` header also works; missing, garbage, expired, revoked and deleted-user tokens are all rejected (find how rspec-rails tests connections; if it lacks a helper, include `ActionCable::Connection::TestCase::Behavior` with `tests ApplicationCable::Connection`). `spec/channels/user_channel_spec.rb`: subscribing is confirmed and streams for the current user; `UserChannel.broadcast_to(user, payload)` is delivered to that stream. Add to the request specs: logout and account deletion each broadcast a `{ "type" => "disconnect" }` message to `"action_cable/#{user.to_gid_param}"`.
- [ ] **Step 2: Run to verify failure:** `docker compose run --rm web bundle exec rspec spec/channels spec/requests`. Expected: `uninitialized constant ApplicationCable` / unmet broadcast expectations.
- [ ] **Step 3: Implement** the three channel files, the `disconnect` class method and its two call sites, and the websocket section of `info.description` (URL `ws://localhost:3000/cable?token=<JWT>`, the subscribe frame `{"command":"subscribe","identifier":"{\"channel\":\"UserChannel\"}"}`, and that logout or account deletion closes the socket).
- [ ] **Step 4: Run to verify pass:** same command. Expected: all examples pass.
- [ ] **Step 5: Prove the token is not logged (Review Focus 1):** connect once with a real token (the smoke script in Task 7 Step 4 does this), then run `grep -c "<the token>" log/development.log`. Expected: `0`.
- [ ] **Step 6: Regenerate Swagger and lint:** same commands as Task 3 Step 5. Expected: the websocket description appears in the doc; no offenses.
- [ ] **Step 7: Commit (only on the owner's go-ahead):** `git add app spec swagger && git commit -m "feat: add authenticated websocket"`

---

### Task 7: CORS and an end-to-end check

**Files:**
- Modify: `Gemfile` (`gem "rack-cors", "~> 3.0"`), `Gemfile.lock`
- Create: `config/initializers/cors.rb` (replace the commented stub), `spec/requests/cors_spec.rb`

**Interfaces:**
- Consumes: all routes from Tasks 3 to 5.
- Produces: `Rack::Cors` allowing origins from `ENV.fetch("CORS_ORIGINS", "http://localhost:5173")` (comma separated), methods `GET POST PATCH DELETE OPTIONS HEAD`, any request headers, applied to all paths.

- [ ] **Step 1: Write the failing spec** (`spec/requests/cors_spec.rb`, plain): an `OPTIONS /login` preflight with `Origin: http://localhost:5173`, `Access-Control-Request-Method: POST`, `Access-Control-Request-Headers: authorization,content-type` returns `Access-Control-Allow-Origin: http://localhost:5173` and allows the `authorization` header; a preflight from `http://evil.example` gets no `Access-Control-Allow-Origin`.
- [ ] **Step 2: Run to verify failure:** `docker compose run --rm web bundle exec rspec spec/requests/cors_spec.rb`. Expected: both examples fail (no CORS headers).
- [ ] **Step 3: Implement** the gem and initializer, run `bundle install`, then `docker compose restart web`.
- [ ] **Step 4: End-to-end smoke against the running server** (a throwaway Node script in the scratchpad, not committed; Node 24 is on the host): sign up, log in, `GET /users/:id` with the token, `PATCH` the name, open a websocket to `ws://localhost:3000/cable?token=<token>` with the header `Origin: http://localhost:5173` and expect `{"type":"welcome"}`, subscribe to `UserChannel` and expect a confirmation, log out, expect a `{"type":"disconnect"...}` frame, then expect 401 `invalid_token` from `GET /users/:id` with the old token. Log in again and delete the account. Expected: every step returns the status above and no password or digest appears in any output.
- [ ] **Step 5: Full verification:** `docker compose run --rm web bundle exec rspec` (all green), `docker compose run --rm web bin/rubocop` (clean), `docker compose run --rm web bundle exec rake rswag:specs:swaggerize && git diff --exit-code -- swagger/` after staging `swagger/` (the doc is current), `docker compose run --rm web bin/brakeman --quiet --no-pager` (no warnings), `docker compose run --rm web bin/bundler-audit` (only the known `image_processing` advisories).
- [ ] **Step 6: Commit (only on the owner's go-ahead):** `git add Gemfile Gemfile.lock config spec && git commit -m "feat: enable CORS for the web frontend"`
