import Config

if System.get_env("VOX_DB_ADAPTER") == "sqlite" do
  config :voxguild, VoxGuild.Repo,
    database: Path.expand("../priv/voxguild_test.sqlite3", __DIR__),
    pool: Ecto.Adapters.SQL.Sandbox,
    pool_size: 1
else
  config :voxguild, VoxGuild.Repo,
    username: System.get_env("POSTGRES_USER", "voxguild"),
    password: System.get_env("POSTGRES_PASSWORD", "voxguild_dev_secret"),
    hostname: System.get_env("POSTGRES_HOST", "localhost"),
    database: System.get_env("POSTGRES_DB_TEST", "voxguild_test"),
    port: String.to_integer(System.get_env("POSTGRES_PORT", "5432")),
    pool: Ecto.Adapters.SQL.Sandbox,
    pool_size: 10
end

config :voxguild, VoxGuildWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base:
    "voxguild_test_secret_key_base_must_be_at_least_64_bytes_long_for_phoenix_sessions_123456",
  server: false

config :voxguild,
  jwt_secret: "voxguild_test_jwt_secret_change_me_min_32_chars",
  internal_shared_secret: "voxguild_test_internal_hmac_secret_min_32_chars",
  voice_sfu_public_ws_url: "ws://localhost:7880/ws/voice",
  voice_sfu_internal_url: "http://localhost:7880",
  upload_dir: Path.expand("../priv/uploads_test", __DIR__),
  upload_max_bytes: 8_388_608

config :pbkdf2_elixir, rounds: 1
config :logger, level: :warning
config :phoenix, :plug_init_mode, :runtime
