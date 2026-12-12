defmodule Kpay.TransactionTest do
  @moduledoc false

  use Learning.DataCase, async: false

  import Ash.Query
  alias Ecto.Adapters.SQL.Sandbox
  alias Kpay.Banking.{Bank, BankTenant}
  alias Kpay.Payment.Transaction
  alias Kpay.Wallets.{Account, Wallet}

  test "atomic update in transaction between 2 accounts" do
    assert {:ok, bank} =
             Bank
             |> Ash.Changeset.for_create(:create, %{name: "NSIA BANK", bic_code: "NSIACIB"})
             |> Ash.create()

    assert {:ok, tenant} =
             BankTenant
             |> Ash.Changeset.for_create(:create, %{slug: "marchant", bank_id: bank.id})
             |> Ash.create()

    assert {:ok, wallet1} =
             Wallet
             |> Ash.Changeset.for_create(
               :create_client_onboarding,
               %{
                 name: "kassim",
                 phone: "0706050403",
                 bank_tenant_id: tenant.id,
                 type: :disponible
               }
             )
             |> Ash.create()

    assert {:ok, wallet2} =
             Wallet
             |> Ash.Changeset.for_create(
               :create_client_onboarding,
               %{name: "jean", phone: "0102030405", bank_tenant_id: tenant.id, type: :disponible}
             )
             |> Ash.create()

    assert {:ok, kassim} =
             Account
             |> filter(wallet_id == ^wallet1.id)
             |> Ash.read_one()

    assert {:ok, jean} =
             Account
             |> filter(wallet_id == ^wallet2.id)
             |> Ash.read_one()

    assert {:ok, kassim_credited} =
             kassim
             |> Ash.Changeset.for_update(:credit, amount: 50_000)
             |> Ash.update()

    assert {:ok, transaction} =
             Transaction
             |> Ash.Changeset.for_create(:transfer,
               from_account_id: kassim_credited.id,
               to_account_id: jean.id,
               amount: 20_000
             )
             |> Ash.create()

    assert transaction.from_account_id == kassim_credited.id
    assert transaction.to_account_id == jean.id
    assert transaction.amount == 20_000
  end

  test " test race condition with async hack" do
    Sandbox.mode(Learning.Repo, {:shared, self()})

    assert {:ok, bank} =
             Bank
             |> Ash.Changeset.for_create(:create, name: "BNI", bic_code: "BNICI")
             |> Ash.create()

    assert {:ok, tenant} =
             BankTenant
             |> Ash.Changeset.for_create(:create, slug: "students", bank_id: bank.id)
             |> Ash.create()

    assert {:ok, wallet_kassim} =
             Wallet
             |> Ash.Changeset.for_create(
               :create_client_onboarding,
               %{
                 name: "kassim",
                 phone: "0707070707",
                 bank_tenant_id: tenant.id,
                 type: :disponible
               }
             )
             |> Ash.create()

    assert {:ok, wallet_jean} =
             Wallet
             |> Ash.Changeset.for_create(
               :create_client_onboarding,
               %{name: "jean", phone: "0505050505", bank_tenant_id: tenant.id, type: :disponible}
             )
             |> Ash.create()

    assert {:ok, kassim} =
             Account
             |> filter(wallet_id == ^wallet_kassim.id)
             |> Ash.read_one()

    assert {:ok, jean} =
             Account
             |> filter(wallet_id == ^wallet_jean.id)
             |> Ash.read_one()

    assert {:ok, kassim_credited} =
             kassim
             |> Ash.Changeset.for_update(:credit, amount: 10_000)
             |> Ash.update()

    attack_map =
      [from_account_id: kassim_credited.id, to_account_id: jean.id, amount: 5000]

    resultat_attaque =
      1..20
      |> Enum.map(fn _ ->
        Task.async(fn ->
          Transaction
          |> Ash.Changeset.for_create(:transfer, attack_map)
          |> Ash.create()
        end)
      end)
      |> Enum.map(fn task -> Task.await(task) end)

    success =
      resultat_attaque
      |> Enum.count(fn res -> match?({:ok, _}, res) end)

    failed =
      resultat_attaque
      |> Enum.count(fn res -> match?({:error, _}, res) end)

    {:ok, source_attack} =
      Account
      |> Ash.get(kassim.id)

    {:ok, dest_attack} =
      Account
      |> Ash.get(jean.id)

    assert success == 2
    assert failed == 18
    assert source_attack.balance == 0
    assert dest_attack.balance == 10_000
  end
end
