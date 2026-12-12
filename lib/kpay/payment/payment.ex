defmodule Kpay.Payment do
  @moduledoc """
  Payment domain to handle resources
  """
  use Ash.Domain

  resources do
    resource(Kpay.Payment.Transaction)
  end
end
