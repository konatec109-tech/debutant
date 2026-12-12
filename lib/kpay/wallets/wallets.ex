defmodule Kpay.Wallets do
  @moduledoc """
  Wallet domain to handle resources
  """
  use Ash.Domain

  resources do
    resource(Kpay.Wallets.Wallet)
    resource(Kpay.Wallets.Account)
  end
end
