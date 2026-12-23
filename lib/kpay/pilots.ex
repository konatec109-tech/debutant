defmodule Kpay.Pilots do
  use Ash.Domain,
    otp_app: :learning

  resources do
    resource Kpay.Pilots.Pilot do
      define :create_pilot, action: :create
      define :get_pilot, action: :read, get_by: [:id]
      define :get_pilot_by_code, action: :read, get_by: [:code ]
    end
  end
end
