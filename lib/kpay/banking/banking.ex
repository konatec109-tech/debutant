defmodule Kpay.Banking do
  @moduledoc """
  Banking Domain to handle resources
  """
  use Ash.Domain

  resources do
    resource(Kpay.Banking.BankTenant)
    resource(Kpay.Banking.Bank)
  end
end
