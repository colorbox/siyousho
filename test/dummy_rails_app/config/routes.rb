Rails.application.routes.draw do
  root "home#index"
  get "/about", to: "home#about"
  get "sign_up", to: "users#new"
  post "users", to: "users#create"
  get "user_dashboard", to: "users#dashboard"

  # Pages for test/system/browser_operations_test.rb.
  get "orders/new", to: "orders#new", as: :new_order
  post "orders", to: "orders#create"
  get "dialogs", to: "playground#dialogs"
  get "elements", to: "playground#elements"
  get "windows", to: "playground#windows"
  get "help", to: "playground#help"
end
