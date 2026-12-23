defmodule Kpay.Pilots.PilotTest do
  use Learning.DataCase, async: true
  alias Kpay.Pilots
  alias Kpay.Pilots.Pilot

  describe "create/1" do
    test "creates a pilot" do

      params = %{code: "abj-2026-12", name: "Abidjan"}
      assert {:ok, pilot} = Pilots.create_pilot(params, actor: %{role: :admin})
      assert pilot.status == :draft
      assert pilot.cert_ttl_hours == 24
      assert pilot.fee_bps == 100
      assert pilot.max_balance == 500_000
      assert pilot.terms_version == "v1.0"
    end

    test "reject invalid code format" do
      for invalid_code <- ["ABJ-2026-12", "abj-26-12", "abj_2026_12"] do
        params = %{code: invalid_code, name: "Abidjan"}
        assert {:error, %Ash.Error.Invalid{errors: errors}} = Pilots.create_pilot(params, actor: %{role: :admin})
        assert Enum.any?(errors, &(&1.field == :code)),
        "Excepted validation failure on :code for #{inspect(invalid_code)}"
      end
    end

    test "reject duplicate code" do
      params = %{code: "abj-2026-10", name: "Abidjan"}
      assert {:ok, _pilot} = Pilots.create_pilot(params, actor: %{role: :admin})
      assert {:error, %Ash.Error.Invalid{errors: errors}} = Pilots.create_pilot(params, actor: %{role: :admin})
      assert Enum.any?(errors, &(&1.field == :code and &1.message =~ "already been taken"))
    end

    test "rejects out of the bounds rules" do

      out_of_bounds = [{:cert_ttl_hours, 0}, {:cert_ttl_hours, 169}, {:fee_bps, -1}, {:fee_bps, 1001}, {:max_balance, 9_999}]
      for {field, invalid_value} <- out_of_bounds do
        params = Map.put(%{code: "abj-2026-11", name: "Abidjan"}, field,  invalid_value)
        assert {:error, %Ash.Error.Invalid{errors: errors}} = Pilots.create_pilot(params, actor: %{role: :admin})

        assert Enum.any?(errors, &(&1.field == field)),
        "Exception validation error on #{inspect(field)} for value #{inspect(invalid_value)}"
      end
    end

    test "db check constraints enforced" do
      now = DateTime.utc_now()

      row = %{
        id: Ecto.UUID.bingenerate(),
        code: "abj-2026-12",
        name: "Abidjan",
        status: "draft",
        cert_ttl_hours: 0,
        fee_bps: 100,
        max_balance: 500_000,
        terms_version: "v1.0",
        inserted_at: now,
        updated_at: now
      }

      error = assert_raise Postgrex.Error, fn -> Learning.Repo.insert_all("pilots", [row]) end
      assert error.postgres.code == :check_violation
      assert error.postgres.constraint == "cert_ttl_hours_range"
    end
  end
end
