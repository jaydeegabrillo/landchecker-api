# Be sure to restart your server when you modify this file.

# The web frontend runs on a different origin, so the browser only lets it call
# this API if we allow that origin here. Allowed origins come from CORS_ORIGINS
# (comma separated); the default is the local Vite dev server.
# Read more: https://github.com/cyu/rack-cors
allowed_origins = ENV.fetch("CORS_ORIGINS", "http://localhost:5173").split(",").map(&:strip).reject(&:empty?)

Rails.application.config.middleware.insert_before 0, Rack::Cors do
  allow do
    origins(*allowed_origins)

    resource "*",
      headers: :any,
      methods: [ :get, :post, :patch, :delete, :options, :head ],
      expose: [ "Retry-After" ], # sent with 429; browsers hide it from JavaScript unless listed here
      max_age: 600
  end
end
