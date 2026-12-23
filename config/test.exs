import Config

config :learning, ecto_repos: [Learning.Repo]

config :learning, Learning.Repo,
  username: "postgres",
  password: "postgres_password",
  database: "learning_test",
  hostname: "localhost",
  pool: Ecto.Adapters.SQL.Sandbox

import Config

# TEST/DEV ONLY - DO NOT USE IN PRODUCTION
config :learning,
  server_signing_seed:
    Base.decode16!("0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20",
      case: :lower
    )
