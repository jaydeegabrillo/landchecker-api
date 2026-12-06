# landchecker-api

Rails 8.1 API (Ruby 3.3, Postgres 17) for a property listings product. The
frontend is a separate repo, `landchecker-web`, which calls this API directly
from the browser.

## Rule: every API endpoint goes into Swagger

Whenever you create or change an API endpoint, add or update it in the Swagger
(OpenAPI) docs in the same piece of work. An undocumented endpoint is not done.
The docs are the contract with `landchecker-web`.

How to document an endpoint:

1. Add a request spec under `spec/requests/` that starts with
   `require "swagger_helper"`. Copy `spec/requests/health_spec.rb`. Describe
   each response (status, schema) and assert it with `run_test!`. The spec is
   both the test and the documentation.
2. Regenerate the doc:
   `docker compose run --rm web bundle exec rake rswag:specs:swaggerize`
3. Commit the updated `swagger/v1/swagger.yaml`. CI fails if it is out of date.

Swagger UI is at http://localhost:3000/api-docs (development and test only).

## Backend requirements

These are the owner's standing requirements for this API. Check new work
against all of them:

- RESTful API design
- PostgreSQL database with proper schema design
- Proper indexing on searchable fields
- Authentication system (JWT or sessions): JWT is built, see `AuthToken`
- ActionCable for WebSocket connections
- Error handling and validation (one JSON error shape, see `ErrorRendering`)
- RSpec tests for critical paths

## Working here

- Everything runs through Docker: `docker compose run --rm web <command>`.
  Do not assume Ruby is installed on the host.
- RSpec is the only test framework: `docker compose run --rm web bundle exec rspec`.
- Lint with `bin/rubocop`; the full local pipeline is `bin/ci`.
- The owner has no Ruby experience. Explain steps and file purposes in plain
  words.
