# frozen_string_literal: true

require 'rails_helper'

RSpec.configure do |config|
  # Specify a root folder where Swagger JSON files are generated
  # NOTE: If you're using the rswag-api to serve API descriptions, you'll need
  # to ensure that it's configured to serve Swagger from the same folder
  config.openapi_root = Rails.root.join('swagger').to_s

  # Define one or more Swagger documents and provide global metadata for each one
  # When you run the 'rswag:specs:swaggerize' rake task, the complete Swagger will
  # be generated at the provided relative path under openapi_root
  # By default, the operations defined in spec files are added to the first
  # document below. You can override this behavior by adding a openapi_spec tag to the
  # the root example_group in your specs, e.g. describe '...', openapi_spec: 'v2/swagger.json'
  config.openapi_specs = {
    'v1/swagger.yaml' => {
      openapi: '3.0.1',
      info: {
        title: 'Landchecker API',
        version: 'v1',
        description: <<~'MARKDOWN'
          JSON API for Landchecker.

          ## Authentication
          Sign up with `POST /users`, log in with `POST /login`, then send the token on every
          other request as `Authorization: Bearer <token>` (use the **Authorize** button above).
          Tokens last 24 hours. `DELETE /logout` revokes the token immediately. Changing the
          password signs the account out on every device: all earlier tokens stop working,
          including the one used for the change, so log in again with the new password.

          ## Errors
          Every error has the same shape: `{ "error": { "code", "message", "details" } }`.
          `details` is only present for 422 and maps each invalid field to its messages.

          ## Rate limits
          `POST /login` allows 10 attempts per IP address and 5 per email within 3 minutes, and
          `POST /users` allows 10 sign-ups per IP address per hour. Beyond that you get `429` with
          code `rate_limited` and a `Retry-After` header (the most seconds you may have to wait).
          No other endpoint is limited.

          ## WebSocket (`/cable`)
          Real-time messages use ActionCable. OpenAPI cannot describe WebSockets, so this is the
          reference. Connect to `ws://localhost:3000/cable?token=<JWT>` with the token from
          `POST /login`. Browsers cannot set headers on a WebSocket, so the token goes in the
          query string; other clients may send an `Authorization: Bearer` header instead.
          An invalid, expired or revoked token is rejected.

          After connecting, subscribe to your private stream by sending:

          `{"command":"subscribe","identifier":"{\"channel\":\"UserChannel\"}"}`

          `UserChannel` carries messages addressed to the logged-in person:

          - `{"type":"watchlist_item_added","watchlist_item":{...}}` (same shape as `POST /watchlist_items` returns)
          - `{"type":"watchlist_item_removed","id":<item id>,"property_id":<property id>}`

          Use them to keep other open tabs and devices in sync. Logging out,
          changing the password or deleting the account closes that person's open sockets. The token is only checked
          when a socket opens, so a socket stays open after its token expires; reconnect to
          check it again.
        MARKDOWN
      },
      paths: {},
      components: {
        securitySchemes: {
          bearerAuth: { type: :http, scheme: :bearer, bearerFormat: 'JWT' }
        },
        schemas: {
          user: {
            type: :object,
            required: %w[id email name created_at updated_at],
            properties: {
              id: { type: :integer },
              email: { type: :string, format: :email },
              name: { type: :string },
              created_at: { type: :string, format: 'date-time' },
              updated_at: { type: :string, format: 'date-time' }
            }
          },
          property: {
            type: :object,
            required: %w[ id title description price discount_price rooms property_type listing_type status
                          address suburb_or_city latitude longitude created_at updated_at ],
            properties: {
              id: { type: :integer },
              title: { type: :string },
              description: { type: :string, nullable: true },
              price: { type: :number, description: 'Sale price, or weekly rent for rentals' },
              discount_price: { type: :number, nullable: true, description: 'Lower price when discounted' },
              rooms: { type: :integer },
              property_type: { type: :string, enum: %w[ house apartment townhouse unit land ] },
              listing_type: { type: :string, enum: %w[ sale rent ] },
              status: { type: :string, enum: %w[ available under_offer sold leased ] },
              address: { type: :string },
              suburb_or_city: { type: :string },
              latitude: { type: :number, nullable: true },
              longitude: { type: :number, nullable: true },
              created_at: { type: :string, format: 'date-time' },
              updated_at: { type: :string, format: 'date-time' },
              watchlist_item_id: {
                type: :integer, nullable: true,
                description: 'Only present when logged in: your watchlist item for this property, or null if not saved'
              }
            }
          },
          page_meta: {
            type: :object,
            required: %w[ page per_page total total_pages ],
            properties: {
              page: { type: :integer },
              per_page: { type: :integer },
              total: { type: :integer, description: 'Matching records across all pages' },
              total_pages: { type: :integer }
            }
          },
          property_page: {
            type: :object,
            required: %w[ data meta ],
            properties: {
              data: { type: :array, items: { '$ref' => '#/components/schemas/property' } },
              meta: { '$ref' => '#/components/schemas/page_meta' }
            }
          },
          watchlist_item: {
            type: :object,
            required: %w[ id created_at property ],
            properties: {
              id: { type: :integer },
              created_at: { type: :string, format: 'date-time', description: 'When it was saved' },
              property: { '$ref' => '#/components/schemas/property' }
            }
          },
          watchlist_page: {
            type: :object,
            required: %w[ data meta ],
            properties: {
              data: { type: :array, items: { '$ref' => '#/components/schemas/watchlist_item' } },
              meta: { '$ref' => '#/components/schemas/page_meta' }
            }
          },
          login_response: {
            type: :object,
            required: %w[token token_type expires_at user],
            properties: {
              token: { type: :string, description: 'JWT; send as "Authorization: Bearer <token>"' },
              token_type: { type: :string, enum: %w[Bearer] },
              expires_at: { type: :string, format: 'date-time' },
              user: { '$ref' => '#/components/schemas/user' }
            }
          },
          error: {
            type: :object,
            required: %w[error],
            properties: {
              error: {
                type: :object,
                required: %w[code message],
                properties: {
                  code: { type: :string, example: 'bad_request' },
                  message: { type: :string }
                }
              }
            }
          },
          validation_error: {
            type: :object,
            required: %w[error],
            properties: {
              error: {
                type: :object,
                required: %w[code message details],
                properties: {
                  code: { type: :string, enum: %w[validation_failed] },
                  message: { type: :string },
                  details: {
                    type: :object,
                    description: 'Each invalid field mapped to its error messages',
                    additionalProperties: { type: :array, items: { type: :string } },
                    example: { email: [ 'has already been taken' ] }
                  }
                }
              }
            }
          }
        }
      },
      servers: [
        {
          url: 'http://localhost:3000',
          description: 'Local development'
        }
      ]
    }
  }

  # Specify the format of the output Swagger file when running 'rswag:specs:swaggerize'.
  # The openapi_specs configuration option has the filename including format in
  # the key, this may want to be changed to avoid putting yaml in json files.
  # Defaults to json. Accepts ':json' and ':yaml'.
  config.openapi_format = :yaml
end
