# landchecker-api: Users, JWT login/logout, websocket (design)

Date: 2026-12-05
Status: proceeding on the owner's go-ahead ("create the api for CRUD users and
Login with JWT for auth") after the calls below were proposed to them. The
owner picked JWT explicitly. The access model (self-service only, no list
endpoint) was proposed with a question and not explicitly answered, so it is a
default the owner can overrule.
Size: project

## Intent and why

`landchecker-api` backs a property listings product where people search listings
and save favourites to a watchlist. People need accounts. This change adds user
accounts with sign-up, login and logout using JWT, an authenticated websocket
connection for later real-time features, and one consistent error format. The
separate `landchecker-web` repo calls the API directly from the browser.

## Goals

- Users CRUD: sign up (public), show, update, delete.
- `POST /login` returns a JWT; `DELETE /logout` revokes it immediately.
- Every other endpoint is private by default and needs a valid token.
- ActionCable websocket at `/cable`, authenticated by the same JWT, with one
  per-user channel.
- One JSON error shape with clear codes, and field-level validation errors.
- RSpec covers the critical paths (below). Every endpoint is in Swagger.
- CORS lets `landchecker-web` (http://localhost:5173) call the API.

## Non-goals

- No admin role, no "list all users" endpoint.
- No email verification, password reset, current-password confirmation on
  change, or refresh tokens. (Login rate limiting was a non-goal here and was
  added on the owner's request after the final review; see below.)
- No real-time feature on the websocket yet (only the authenticated channel).
- No production origin/host configuration (no deploy wiring exists yet).
- No changes to `landchecker-web`.

## Anti-goals

- A logout that does nothing (a stolen or logged-out token keeps working).
- Login errors that reveal whether an email has an account.
- Any response, log line or error that exposes `password_digest` or a password.
- Accepting a token with an unexpected signing algorithm (such as `none`).
- Endpoints that exist but are missing from Swagger.

## Constraints

- Rails 8.1 API-only, Ruby 3.3, Postgres 17, all in Docker. No Ruby on the host.
- RSpec only; request specs use `rswag` so each doubles as its Swagger entry
  (see `CLAUDE.md` and `spec/requests/health_spec.rb`).
- The Swagger doc is generated and committed; CI fails if it is stale.
- Browsers cannot set headers on a WebSocket, so the websocket token travels in
  the query string. `token` is already in Rails `filter_parameters`, so it is
  not logged.
- ActionCable adapters: `async` (development), `test`, `solid_cable`
  (production), already configured in `config/cable.yml`.
- The owner has no Ruby experience: explain in plain words.

## Approaches

| | Description | Trade-off |
|---|---|---|
| **A (chosen)** | JWT in a Bearer header, plus a revoked-token table checked on every request | Works across origins with no cookies or CSRF. Logout needs one small table |
| B | Rails 8 built-in auth (cookie sessions, `sessions` table) | Least code and instant revocation, but cookies across `localhost:5173` and `:3000` need credentialed CORS and CSRF handling, and the owner asked for JWT |
| C | Opaque random tokens stored in the database | Simplest revocation, but is not JWT |

The owner chose JWT (A).

## Decisions

Decided with the owner:
- JWT for authentication. Users CRUD, login, logout.
- ActionCable websocket connections.
- Error handling and validation.
- RSpec tests for the critical paths.
- Every endpoint documented in Swagger (standing rule in `CLAUDE.md`).

My calls (owner can overrule):
- Access model: anyone can sign up; a logged-in person can show, update and
  delete only their own account (any other id gets 403, whether or not it
  exists, so ids cannot be probed). No admin, no list endpoint.
- Token: JWT signed HS256 with a key derived from `secret_key_base`, 24-hour
  expiry, claims `sub` (user id), `jti`, `ver` (the user's `token_version`),
  `iat`, `exp`. Decoding pins HS256 and requires `exp`, `sub`, `jti` and `ver`.
- Logout stores the token's `jti` in a `revoked_tokens` table until it would
  have expired; expired rows are deleted on each logout.
- Rate limiting (added after the final review, on the owner's request), using
  Rails' built-in `rate_limit` backed by `Rails.cache` (Solid Cache in
  production): `POST /login` allows 10 attempts per IP address and 5 per email
  (case and padding ignored) within 3 minutes; `POST /users` allows 10 sign-ups
  per IP address per hour. Over the limit: 429, error code `rate_limited`,
  `Retry-After` set to the window length (CORS exposes that header to the web
  app). A blocked login never checks the password. Nothing else is limited.
  Known trade-off: someone can lock a victim's login for a few minutes by
  spamming that email. Behind a proxy, Rails must trust it for the IP to be the
  real client address.
- Changing the password signs the person out everywhere (added after the final
  review): `users.token_version` goes up by one, so every token issued before
  the change stops working, and the person's open sockets are disconnected. The
  token used for the change stops working too; the client logs in again with
  the new password. A person who changes their password after a suspected theft
  gets the thief locked out.
- User: `email` (stripped and lowercased, unique, valid format), `name`
  (required, at most 100 characters), password (`has_secure_password`, at least
  8 characters). JSON for a user is `id`, `email`, `name`, `created_at`,
  `updated_at` only.
- Sign-up returns the user (201) and does not log the person in; the client
  then calls login.
- Request bodies: `{ "user": { "email", "name", "password" } }` for users;
  flat `{ "email", "password" }` for login. A missing or wrong-shaped body is
  400, and so is any `email`, `name` or `password` that is not a string
  (numbers, booleans, arrays, objects). `null` is not a wrong type: it stays a
  422 on that field.
- Websocket: `identified_by :current_user` (a single identifier, because
  ActionCable can only disconnect a connection when given all of its
  identifiers); token read from `?token=` (or an `Authorization` header for
  non-browser clients); bad, expired or revoked tokens are rejected. One
  channel, `UserChannel`, streams for the current user. Logout and deleting an
  account disconnect all of that user's open sockets; a person's other devices
  simply reconnect with their own still-valid tokens.
- Known limit: an already-open socket is not closed when its token expires; the
  token is only checked at connect time.
- Websocket usage is described in the OpenAPI `info.description`, since OpenAPI
  cannot describe WebSockets.
- Routes are unversioned (like `/up`). `PUT` is not routed (only `PATCH`) so
  every route is documented.
- CORS via `rack-cors`; allowed origins come from `CORS_ORIGINS` (comma
  separated), default `http://localhost:5173`.
- A JSON `exceptions_app` so unknown routes and unexpected errors also return
  the standard error shape.

## API contract

| Endpoint | Auth | Success | Errors |
|---|---|---|---|
| `POST /users` | public | 201 user | 400 body shape, 422 validation, 429 rate limit |
| `GET /users/:id` | self | 200 user | 401, 403 |
| `PATCH /users/:id` | self | 200 user | 400, 401, 403, 422 |
| `DELETE /users/:id` | self | 204 | 401, 403 |
| `POST /login` | public | 200 `{ token, token_type: "Bearer", expires_at, user }` | 400 body shape, 401 `invalid_credentials`, 429 rate limit |
| `DELETE /logout` | token | 204 | 401 |
| `GET /cable` (WebSocket) | token | upgrade | rejected (401-style close) |

Error body: `{ "error": { "code", "message", "details" } }`, where `details` is
present only for 422 and maps each field to its messages. Codes:
`bad_request` (400), `unauthenticated`, `invalid_token`, `token_expired`,
`invalid_credentials` (401), `forbidden` (403), `not_found` (404),
`validation_failed` (422), `rate_limited` (429), `internal_error` (500). 401
responses carry `WWW-Authenticate: Bearer`; 429 responses carry `Retry-After`.

## Critical paths the tests must cover

- Sign-up: success, duplicate email (case-insensitive), each validation, no
  secret fields in any response.
- Login: success; wrong password and unknown email give the same 401 body.
- Token: expired, tampered, `alg: none`, revoked (after logout), and token for
  a deleted user are all rejected.
- Logout: revokes the token, which then fails everywhere including the
  websocket.
- Authorization: another person's id gets 403 on show, update and delete.
- Update: password change takes effect (old password fails, new one works),
  signs out every earlier token and disconnects the sockets; changing only the
  name or email does neither.
- Wrong-typed fields (numbers, booleans, arrays, objects) are 400, never 500 and
  never silently ignored.
- Delete: account gone, its token stops working, its sockets are disconnected.
- Logout: also disconnects the user's open sockets.
- Errors: malformed JSON and unknown routes return the standard error shape.
- Websocket: connection accepted only with a valid token; the channel streams
  for the current user.

## Done means

- `docker compose run --rm web bundle exec rspec` passes and covers the above.
- `bin/rubocop` is clean and `swagger/v1/swagger.yaml` is regenerated and
  committed; the CI drift check passes.
- All endpoints above appear in Swagger UI at http://localhost:3000/api-docs
  with a working "Authorize" (Bearer) button.
- A real browser-style flow works against the running server: sign up, log in,
  call a private endpoint with the token, log out, and see the token rejected.
- No secret appears in responses or logs.

## Left to the builder

Migration details and indexes, file layout under `app/` (suggested:
`app/services/auth_token.rb`, a controller concern for authentication and error
rendering), exact wording of error messages, OpenAPI component naming, how to
test the websocket connection with rspec-rails, and RuboCop adjustments.
