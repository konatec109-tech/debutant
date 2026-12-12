defmodule Kpay.Wallets.Account do
  @moduledoc """
  Account resource schema for database
  """
  use Ash.Resource,
    domain: Kpay.Wallets,
    data_layer: AshPostgres.DataLayer

  postgres do
    table("kpay_accounts")
    repo(Learning.Repo)
  end

  attributes do
    uuid_primary_key(:id)

    attribute :name, :string do
      allow_nil?(false)
    end

    attribute :phone, :string do
      allow_nil?(true)

      constraints(
        min_length: 10,
        max_length: 10,
        match: ~r/^[0-9]+$/
      )
    end

    attribute :balance, :integer do
      allow_nil?(false)
      default(0)
    end

    attribute(:type, :atom,
      default: :disponible,
      constraints: [one_of: [:disponible, :encaissement, :commission, :reserve]],
      allow_nil?: false
    )
  end

  identities do
    identity(:unique_account, [:phone])
  end

  relationships do
    belongs_to :wallet, Kpay.Wallets.Wallet do
      allow_nil?(true)
      attribute_writable?(true)
    end

    belongs_to :bank_tenant, Kpay.Banking.BankTenant do
      allow_nil?(true)
      attribute_writable?(true)
    end
  end

  actions do
    defaults([:read, :update])

    create :create do
      accept([:name, :phone, :wallet_id, :bank_tenant_id, :type])
    end

    update :debit do
      argument :amount, :integer do
        allow_nil?(false)
      end

      validate compare(:balance, greater_than_or_equal_to: arg(:amount)) do
        message("insufficient fund for this operation")
      end

      change(atomic_update(:balance, expr(balance - ^arg(:amount))))
    end

    update :credit do
      argument :amount, :integer do
        allow_nil?(false)
      end

      change(atomic_update(:balance, expr(balance + ^arg(:amount))))
    end

    create :internal_account do
      argument(:name, :string, allow_nil?: false)
      argument(:bank_tenant_id, :uuid, allow_nil?: false)

      argument(:type, :atom,
        allow_nil?: false,
        default: :commission,
        constraints: [one_of: [:disponible, :encaissement, :commission, :reserve]]
      )

      validate argument_equals(:type, :commission) do
        message("only commission account can be created for internal use")
      end
    end
  end
end
