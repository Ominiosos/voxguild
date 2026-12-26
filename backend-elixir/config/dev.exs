import Config

if System.get_env("VOX_DB_ADAPTER") == "sqlite" do
  config :voxguild, VoxGuild.Repo,
    database: Path.expand("../priv/voxguild_dev.sqlite3", __DIR__),
    pool_size: 5,
    stacktrace: true
else
  config :voxguild, VoxGuild.Repo,
    username: System.get_env("POSTGRES_USER", "voxguild"),
    password: System.get_env("POSTGRES_PASSWORD", "voxguild_dev_secret"),
    hostname: System.get_env("POSTGRES_HOST", "localhost"),
    database: System.get_env("POSTGRES_DB", "voxguild_dev"),
    port: String.to_integer(System.get_env("POSTGRES_PORT", "5432")),
    stacktrace: true,
    show_sensitive_data_on_connection_error: false,
    pool_size: 10
end

config :voxguild, VoxGuildWeb.Endpoint,
  http: [ip: {0, 0, 0, 0}, port: String.to_integer(System.get_env("PHX_PORT", "4000"))],
  check_origin: false,
  code_reloader: false,
  debug_errors: false,
  secret_key_base:
    System.get_env(
      "SECRET_KEY_BASE",
      "voxguild_dev_secret_key_base_must_be_at_least_64_bytes_long_for_phoenix_sessions_123456"
    )

config :voxguild,
  jwt_secret: System.get_env("JWT_SECRET", "voxguild_jwt_secret_change_me_in_production_min_32_chars"),
  internal_shared_secret:
    System.get_env(
      "INTERNAL_SHARED_SECRET",
      "voxguild_internal_hmac_secret_change_me_min_32_chars"
    ),
  voice_sfu_public_ws_url: System.get_env("VOICE_SFU_PUBLIC_WS_URL", "ws://localhost:7880/ws/voice"),
  voice_sfu_internal_url: System.get_env("VOICE_SFU_INTERNAL_URL", "http://localhost:7880"),
  upload_dir: Path.expand("../priv/uploads", __DIR__),
  upload_max_bytes: String.to_integer(System.get_env("UPLOAD_MAX_BYTES", "8388608"))

config :logger, :console, format: "[$level] $message\n"
config :phoenix, :stacktrace_depth, 20
config :phoenix, :plug_init_mode, :runtime
