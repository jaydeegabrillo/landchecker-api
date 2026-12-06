class ApplicationController < ActionController::API
  include ErrorRendering
  include Authentication

  # Request bodies are explicit ({ "user": { ... } }); do not let Rails guess a
  # root key, which would silently drop attributes such as `password`.
  wrap_parameters false
end
