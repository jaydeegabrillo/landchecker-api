Rails.application.routes.draw do
  # Swagger UI and the OpenAPI document. Development and test only: the rswag
  # gems are not installed in production, so the mounts must not exist there.
  if Rails.env.local?
    mount Rswag::Ui::Engine => "/api-docs"
    mount Rswag::Api::Engine => "/api-docs"
  end

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Only PATCH is routed for update (no PUT), so every route is in Swagger.
  resources :users, only: %i[ create show destroy ] do
    # "My listings": the properties this person is the seller of.
    resources :properties, only: :index, controller: "user_listings"
  end
  patch "users/:id" => "users#update"

  post "login" => "sessions#create"
  delete "logout" => "sessions#destroy"

  # Only PATCH is routed for update (no PUT), so every route is in Swagger.
  resources :properties, only: %i[ index show create destroy ]
  patch "properties/:id" => "properties#update"
  resources :watchlist_items, only: %i[ index create destroy ]

  # Defines the root path route ("/")
  # root "posts#index"
end
