import Config

if config_env() == :prod do
  seed =
    "KPAY_SERVER_SIGNING_SEED"
    |> System.get_env()
    |> Kpay.Config.parse_signing_seed!()

  config :learning, server_signing_seed: seed
end
