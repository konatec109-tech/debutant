defmodule Kpay.ConfigTest do
  use ExUnit.Case
  import ExUnit.CaptureLog
  alias Kpay.Config

  test "valid hex seed loads 32 bytes" do
    hex = "412d3b031a91c14bc92982a447c6401e083aacda35492f839cb2bcc7a0431845"
    seed = Config.parse_signing_seed!(hex)

    assert is_binary(seed) == true
    assert byte_size(seed) == 32
  end

  test "rejects short or long seed" do
    hex_short = "8bf308d438e3e1e3e9fde39d995e447435a481a1ce81579f0c632e2e336ba3"
    hex_long = "a7ded87307aa244f13ed1fa0beb36958eefe8a0f7f4663ace275bd6e9422c3a8f3"

    assert_raise ArgumentError, fn -> Config.parse_signing_seed!(hex_short) end

    error =
      assert_raise ArgumentError, fn -> Config.parse_signing_seed!(hex_long) end

    refute String.contains?(error.message, "32 bytes")
  end

  test "reject non hex characters" do
    hex = "0165281ad0a4367e5bfa9c22a68zz533ab9ba318cf9b49543ea4a47c99867a1e"
    assert_raise ArgumentError, fn -> Config.parse_signing_seed!(hex) end
  end

  test "never leak secret in error or logs" do
    hex = "eb3276dc17e9082bf57d0e8ac0e02357a306ec98d79aea173a02c63fc5247279d4"
    secret = String.slice(hex, 0, 10)

    log =
      capture_log(fn ->
        error = assert_raise ArgumentError, fn -> Config.parse_signing_seed!(hex) end
        refute String.contains?(error.message, secret)
      end)

    refute String.contains?(log, secret)
  end
end
