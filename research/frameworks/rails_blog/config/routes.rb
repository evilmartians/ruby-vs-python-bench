Rails.application.routes.draw do
  resources :posts, only: [ :index, :show ] do
    resources :comments, only: :create
  end

  namespace :api do
    resources :posts, only: :index, defaults: { format: :json }
  end

  get "up" => "rails/health#show", as: :rails_health_check
  root "posts#index"
end
