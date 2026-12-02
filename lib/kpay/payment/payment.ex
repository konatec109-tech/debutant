defmodule Kpay.Payment do
  use Ash.Domain

  resources do
    resource(Kpay.Payment.Transaction)
  end
end
