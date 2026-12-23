defmodule Kpay.Pilots.Pilot do
  use Ash.Resource,
    otp_app: :learning,
    data_layer: AshPostgres.DataLayer,
    domain: Kpay.Pilots,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table("pilots")
    repo(Learning.Repo)

    check_constraints do
      check_constraint(:cert_ttl_hours, "cert_ttl_hours_range",
        check: "cert_ttl_hours >= 1 AND cert_ttl_hours <= 168"
      )

      check_constraint(:fee_bps, "fee_bps_range", check: "fee_bps >=0 AND fee_bps <= 1000")
      
      check_constraint(:max_balance, "max_balance_min", check: "max_balance >= 10000")
    end
  end

  attributes do
    uuid_primary_key(:id)

    attribute(:code, :string,
      allow_nil?: false,
      constraints: [match: ~r/^[a-z]{3}-[0-9]{4}-[0-9]{2}$/, min_length: 3, max_length: 32]
    )

    attribute(:name, :string, allow_nil?: false, constraints: [min_length: 2, max_length: 80])

    attribute(:status, :atom,
      default: :draft,
      constraints: [one_of: [:draft, :active, :closing, :closed]]
    )

    attribute(:cert_ttl_hours, :integer,
      allow_nil?: false,
      default: 24,
      constraints: [min: 1, max: 168]
    )

    attribute(:fee_bps, :integer,
      allow_nil?: false,
      default: 100,
      constraints: [min: 0, max: 1000]
    )

    attribute(:max_balance, :integer,
      allow_nil?: false,
      default: 500_000,
      constraints: [min: 10000]
    )

    attribute(:terms_version, :string,
      allow_nil?: false,
      default: "v1.0",
      constraints: [match: ~r/^v\d+\.\d+$/]
    )

    timestamps(type: :utc_datetime_usec)
  end

  identities do
    identity(:unique_code, [:code])
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [:code, :name, :cert_ttl_hours, :fee_bps, :max_balance, :terms_version]
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if always()
    end

    policy action_type([:create, :destroy]) do
      authorize_if actor_attribute_equals(:role, :admin)
    end
  end

end
