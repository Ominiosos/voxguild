defmodule VoxGuildWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :voxguild

  socket "/socket", VoxGuildWeb.UserSocket,
    websocket: [connect_info: [:peer_data], timeout: 45_000],
    longpoll: false

  # Only public desktop installer packages under /uploads/releases are served statically.
  # Private user chat & DM attachments require HMAC-signed URLs via /api/media/:filename.
  plug Plug.Static,
    at: "/uploads/releases",
    from: {__MODULE__, :releases_dir, []},
    gzip: false

  plug VoxGuildWeb.Plugs.SecurityHeadersPlug

  plug CORSPlug,
    origin: ["*"],
    methods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    headers: ["Authorization", "Content-Type", "Accept", "X-Vox-Internal-Secret"]

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    length: 12_000_000,
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug Plug.Head
  plug VoxGuildWeb.Router

  def upload_dir do
    Application.fetch_env!(:voxguild, :upload_dir)
  end

  def releases_dir do
    Path.join(upload_dir(), "releases")
  end
end
