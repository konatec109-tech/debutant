defmodule Kpay.Config do
  @moduledoc """
  Validates and parses runtime security parameters without exposing secrets.
  """
  @spec parse_signing_seed!(String.t() | nil) :: <<_::256>>
  def parse_signing_seed!(hex) when is_binary(hex) do
    hex
    |> String.trim()
    |> Base.decode16(case: :mixed)
    |> case do
      {:ok, <<seed::binary-size(32)>>} ->
        seed

      _ ->
        raise ArgumentError, "KPAY_SERVER_SIGNING_SEED must be a valid 32-byte hex string"
    end
  end

  def parse_signing_seed!(_invalid) do
    raise ArgumentError, "KPAY_SERVER_SIGNING_SEED must be a valid 32-byte hex string"
  end
end
