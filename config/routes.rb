Rails.application.routes.draw do
  # Health check for Docker and load balancers: 200 once the app has booted.
  get 'up' => 'rails/health#show', as: :rails_health_check

  get 'login' => 'sessions#new'
  post 'login' => 'sessions#create'
  delete 'logout' => 'sessions#destroy'
  get 'auth/:provider/callback' => 'sessions#omniauth'
  get 'auth/failure' => 'sessions#failure'

  lifecycle = -> { member { %i[pause resume renew expire].each { |action| post action } } }

  resources :leases, &lifecycle
  resources :api_keys, only: %i[index new create destroy]
  resources :users, only: %i[index show new create destroy]
  resource :network, only: :show, controller: 'network'
  root 'leases#index'

  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      resources :leases, only: %i[index show create update destroy], &lifecycle
      resources :api_keys, only: %i[index show create update destroy]
      resources :users, only: %i[index show create destroy]
      get 'me' => 'users#me'
      get 'network' => 'network#show'
      scope 'member_zone', controller: 'member_zone', as: 'member_zone' do
        %i[health issue revoke pause resume].each { |action| post action }
      end
    end
  end
end
