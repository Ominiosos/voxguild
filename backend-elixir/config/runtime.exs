import Config

# Helper to sanitize cloud Postgres URLs (e.g. Neon.tech ?sslmode=require&channel_binding=require)
# so Ecto/Postgrex never crashes on libpq-only query flags and enables TLS SNI automatically.
parse_postgres_url = fn raw_url ->
  uri = URI.parse(raw_url)
  query_map = if uri.query, do: URI.decode_query(uri.query), else: %{}

  needs_ssl =
    query_map["sslmode"] in ["require", "verify-ca", "verify-full"] or
      (is_binary(uri.host) and
         (String.contains?(uri.host, "neon.tech") or
            String.contains?(uri.host, "supabase") or
            String.contains?(uri.host, "render.com") or
            String.contains?(uri.host, "railway")))

  cleaned_query =
    query_map
    |> Map.drop(["sslmode", "channel_binding", "options"])
    |> URI.encode_query()

  clean_url =
    %{uri | query: if(cleaned_query == "", do: nil, else: cleaned_query)}
    |> URI.to_string()

  extra_opts =
    if needs_ssl and is_binary(uri.host) do
      [
        ssl: [
          verify: :verify_none,
          server_name_indication: String.to_charlist(uri.host)
        ],
        prepare: :unnamed
      ]
    else
      []
    end

  {clean_url, extra_opts}
end

if System.get_env("PHX_SERVER") do
  config :voxguild, VoxGuildWeb.Endpoint, server: true
end

# Shared TURN/STUN cloud WebRTC overrides (dev & prod)
if stun_urls = System.get_env("SFU_STUN_URLS") do
  config :voxguild, stun_urls: stun_urls
end

if turn_urls = System.get_env("TURN_URLS") do
  config :voxguild,
    turn_urls: turn_urls,
    turn_username: System.get_env("TURN_USERNAME", ""),
    turn_credential: System.get_env("TURN_CREDENTIAL", "")
end

if config_env() == :dev do
  if secret_key_base = System.get_env("SECRET_KEY_BASE") do
    config :voxguild, VoxGuildWeb.Endpoint, secret_key_base: secret_key_base
  end

  if jwt_secret = System.get_env("JWT_SECRET") do
    config :voxguild, jwt_secret: jwt_secret
  end

  if internal_secret = System.get_env("INTERNAL_SHARED_SECRET") do
    config :voxguild, internal_shared_secret: internal_secret
  end

  if ws_url = System.get_env("VOICE_SFU_PUBLIC_WS_URL") do
    config :voxguild, voice_sfu_public_ws_url: ws_url
  end

  if internal_url = System.get_env("VOICE_SFU_INTERNAL_URL") do
    config :voxguild, voice_sfu_internal_url: internal_url
  end

  # Allow connecting local dev directly to Neon.tech Postgres when VOX_DB_ADAPTER != sqlite
  if System.get_env("VOX_DB_ADAPTER") != "sqlite" do
    if db_url = System.get_env("NEON_DATABASE_URL") || System.get_env("DATABASE_URL") do
      if String.contains?(db_url, "neon.tech") or String.contains?(db_url, "sslmode=") do
        {clean_url, ssl_opts} = parse_postgres_url.(db_url)
        config :voxguild, VoxGuild.Repo, Keyword.merge([url: clean_url, pool_size: 8], ssl_opts)
      end
    end
  end
end

if config_env() == :prod do
  raw_database_url =
    System.get_env("NEON_DATABASE_URL") ||
      System.get_env("DATABASE_URL") ||
      raise "environment variable DATABASE_URL (e.g. from Neon.tech) is missing."

  {clean_db_url, ssl_repo_opts} = parse_postgres_url.(raw_database_url)

  config :voxguild,
         VoxGuild.Repo,
         Keyword.merge(
           [
             url: clean_db_url,
             pool_size: String.to_integer(System.get_env("POOL_SIZE") || "16")
           ],
           ssl_repo_opts
         )

  raw_secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise "environment variable SECRET_KEY_BASE is missing."

  if byte_size(raw_secret_key_base) < 32 or String.contains?(raw_secret_key_base, "change_me") do
    raise "SECRET_KEY_BASE is too weak or uses a placeholder value."
  end

  # Render's generateValue: true emits a 256-bit (44-char base64) CSPRNG secret,
  # whereas Phoenix.Endpoint requires >= 64 bytes. Deterministically expand <64B
  # secrets via SHA-512 (128 hex bytes) while preserving all 256 bits of entropy.
  secret_key_base =
    if byte_size(raw_secret_key_base) >= 64 do
      raw_secret_key_base
    else
      :crypto.hash(:sha512, raw_secret_key_base) |> Base.encode16(case: :lower)
    end

  jwt_secret = System.get_env("JWT_SECRET") || raise "environment variable JWT_SECRET is missing."

  if byte_size(jwt_secret) < 32 or String.contains?(jwt_secret, "change_me") do
    raise "JWT_SECRET is too weak or uses a placeholder value."
  end

  internal_secret =
    System.get_env("INTERNAL_SHARED_SECRET") ||
      raise "environment variable INTERNAL_SHARED_SECRET is missing."

  if byte_size(internal_secret) < 32 or String.contains?(internal_secret, "change_me") do
    raise "INTERNAL_SHARED_SECRET is too weak or uses a placeholder value."
  end

  host = System.get_env("RENDER_EXTERNAL_HOSTNAME") || System.get_env("PHX_HOST") || "localhost"
  port = String.to_integer(System.get_env("PHX_PORT") || System.get_env("PORT") || "4000")

  config :voxguild, VoxGuildWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [ip: {0, 0, 0, 0}, port: port],
    check_origin: false,
    secret_key_base: secret_key_base

  config :voxguild,
    jwt_secret: jwt_secret,
    internal_shared_secret: internal_secret,
    voice_sfu_public_ws_url:
      System.get_env("VOICE_SFU_PUBLIC_WS_URL", "ws://localhost:7880/ws/voice"),
    voice_sfu_internal_url: System.get_env("VOICE_SFU_INTERNAL_URL", "http://voice-go:7880"),
    upload_dir: System.get_env("UPLOAD_DIR", "/app/priv/uploads"),
    upload_max_bytes: String.to_integer(System.get_env("UPLOAD_MAX_BYTES", "8388608"))
end
