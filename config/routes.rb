Rails.application.routes.draw do
  get "encoder_projects/copy_versions/:record_id/:id", to: "encoder_projects/copy_versions#show", as: :encoder_copy_version
  resource :montage, only: :show, controller: "montages"
  get "encoder_projects/preparations/:record_id", to: "encoder_projects/preparations#show", as: :encoder_project_preparation
  post "encoder_projects/launch_binding", to: "encoder_projects/launch_bindings#create"
  get "encoder_projects/local_records", to: "encoder_projects/local_records#show"
  post "encoder_projects/local_records", to: "encoder_projects/local_records#create"
  get "encoder_projects/association", to: "encoder_projects/associations#show"
  post "encoder_projects/association", to: "encoder_projects/associations#create"
  get "encoder_projects/episode", to: "encoder_projects/episodes#show"
  post "encoder_projects/episode", to: "encoder_projects/episodes#create"
  post "encoder_projects/identify", to: "encoder_projects/identifications#create"
  get "encoder_projects/dvd_menu_series", to: "encoder_projects/dvd_menu_catalogues#series"
  get "encoder_projects/dvd_menu_preparations", to: "encoder_projects/dvd_menu_catalogues#preparations"
  get "encoder_projects/dvd_menu_catalogue", to: "encoder_projects/dvd_menu_catalogues#show"
  post "encoder_projects/dvd_menu_selection", to: "encoder_projects/dvd_menu_catalogues#select_episode"
  get "encoder_projects/dvd_menu_catalogue/:ean", to: "encoder_projects/dvd_menu_catalogues#show"
  get "encoder_projects/catalogue", to: "encoder_projects/catalogue#show"
  post "encoder_projects/catalogue", to: "encoder_projects/catalogue#create"
  devise_for :users
  root to: "pages#home"
  get "a-regarder", to: "watchlist#index", as: :watchlist
  get "a-regarder/copies/:id", to: "watchlist_copies#show", as: :watchlist_copy
  get "credits", to: "pages#credits", as: :credits
  resources :copy_retirements, only: %i[new create]
  resource :library_inventory, only: :show, controller: 'library_inventory' do
    post :refresh
    post :preview_removals
    post :attach_copy, to: 'library_inventory_copy_attachments#create'
    post :preview_attachments, to: 'library_inventory_copy_attachments#preview'
    post :attach_copies, to: 'library_inventory_copy_attachments#create_batch'
    post :remove_copies
  end
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Defines the root path route ("/")
  resource :reconciliation_workbench, only: :show, controller: "reconciliation_workbench/dashboard" do
    get :status
    get :exceptions
    post :refresh
    post :apply
    post :proposals
    post :stop
    resources :reviews, only: %i[index create], controller: "reconciliation_workbench/reviews"
    resources :families, only: :show, controller: "reconciliation_workbench/families" do
      post :decision, on: :member
      post :arbitrate, on: :member
    end
  end
  resources :genders, except: :show
  resources :language_versions, except: :show
  resource :tv_guide, only: :show
  resource :tv_series_advice, only: :update, controller: 'tv_series_advice'
  resource :tv_guide_scheduling_risks, only: :create
  resource :tv_channel_preferences, only: %i[edit update]
  resources :tv_kaffeine_schedules, only: :index
  resources :tv_recording_intents, only: %i[index create destroy] do
    post :reconcile, on: :collection, to: "tv_recording_intent_reconciliations#create"
    post :dismiss_advice, on: :collection
    resource :schedule, only: :create, controller: "tv_recording_intent_schedules"
    resource :correction, only: %i[edit create], controller: "tv_recording_intent_corrections"
    resource :schedule_title, only: :create, controller: "tv_recording_intent_schedule_titles"
    resource :recording_confirmation, only: %i[create destroy],
             controller: "tv_recording_confirmations"
  end
  resources :dvd_preparations, only: %i[index show create update] do
    post :lookup, on: :member
  end
  resource :dvd_scan, controller: "dvd_scans", only: %i[show create]
  resource :dvd_catalogue, only: %i[show create], controller: "dvd_catalogues"
  resources :dvd_editions, only: [] do
    resource :contents, only: %i[edit update], controller: "dvd_contents"
  end
  resource :record_search, only: :show, controller: "record_search" do
    get :results
  end
  resources :records do
    resources :copies, only: [] do
      resource :condition, only: %i[edit update], controller: 'record_copy_conditions'
    end
    resources :copy_relinks, only: %i[new create], controller: 'record_copy_relinks'
    resources :copy_removals, only: %i[new create], controller: 'record_copy_removals'
    resource :live, only: :show, controller: "record_live"
    resource :poster, only: %i[show update destroy], controller: "record_posters" do
      post :fetch, on: :member
      get :review, on: :member
      post :preview, on: :member
      get :preview_image, on: :member
      post :confirm, on: :member
    end
    resource :rating, only: :update, controller: "record_ratings"
    resource :states, only: :update, controller: "record_states"
    resource :hierarchy_placement,
             controller: "record_hierarchy_placements",
             only: %i[edit update]
    resource :child_qualification,
             controller: "record_child_qualifications",
             only: %i[edit update] do
      patch :metadata_modes
    end
    member do
      get :new_child
      post :new_child
    end
  end
  resources :media, except: :show
  resources :countries, except: :show
end

