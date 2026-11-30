defmodule Kpay.Wallets.User do
  use Ash.Resource,
  domain: Kpay.Wallets,
  data_layer: AshPostgres.DataLayer,
  extensions: [AshAuthentication]

  postgres do
    table "kpay_users"
    repo Learning.Repo
  end

  authentication do
    strategies do
      password :password do
        identity_field :phone
        hashed_password_field :hashed_password
        confirmation_required? true
        sign_up_accept [:name]
        sign_in_action_name :sign_in
        end
    end
  end
end
