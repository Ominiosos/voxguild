import Config

config :voxguild,
  ecto_repos: [VoxGuild.Repo],
  generators: [timestamp_type: :utc_datetime, binary_id: true]

config :voxguild, VoxGuildWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [json: VoxGuildWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: VoxGuild.PubSub,
  live_view: [signing_salt: "voxguild_lv_salt"]

config :phoenix, :json_library, Jason

config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

import_config "#{config_env()}.exs"
