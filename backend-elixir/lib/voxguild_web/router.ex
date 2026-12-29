defmodule VoxGuildWeb.Router do
  use VoxGuildWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :auth_rate_limit do
    plug VoxGuildWeb.Plugs.RateLimitPlug, scope: :auth, max: 12, window: 60
  end

  pipeline :authenticated do
    plug VoxGuildWeb.Plugs.AuthPlug
    plug VoxGuildWeb.Plugs.RateLimitPlug, scope: :api, max: 180, window: 60
  end

  pipeline :internal do
    plug VoxGuildWeb.Plugs.InternalAuthPlug
  end

  scope "/", VoxGuildWeb do
    pipe_through :browser

    get "/", ReleaseController, :portal
    get "/download", ReleaseController, :portal
  end

  scope "/api", VoxGuildWeb do
    pipe_through :api

    get "/health", HealthController, :index
    get "/releases/latest", ReleaseController, :latest
    get "/media/:filename", UploadController, :show_media
  end

  scope "/api", VoxGuildWeb do
    pipe_through [:api, :auth_rate_limit]

    post "/auth/register", AuthController, :register
    post "/auth/login", AuthController, :login
  end

  scope "/api", VoxGuildWeb do
    pipe_through [:api, :authenticated]

    post "/auth/refresh", AuthController, :refresh
    post "/auth/logout", AuthController, :logout
    get "/me", UserController, :me
    patch "/me", UserController, :update_me
    post "/me/password", UserController, :change_password
    get "/users/search", UserController, :search

    get "/friends", FriendController, :index
    post "/friends/request", FriendController, :create_request
    post "/friends/:id/accept", FriendController, :accept
    delete "/friends/:id", FriendController, :delete
    post "/friends/block", FriendController, :block

    post "/uploads", UploadController, :create
    get "/emojis", CustomMediaController, :index
    post "/emojis", CustomMediaController, :create
    delete "/emojis/:id", CustomMediaController, :delete

    get "/servers", ServerController, :index
    post "/servers", ServerController, :create
    post "/servers/join", ServerController, :join
    get "/servers/:server_id", ServerController, :show
    patch "/servers/:server_id", ServerController, :update
    delete "/servers/:server_id", ServerController, :delete
    delete "/servers/:server_id/leave", ServerController, :leave
    patch "/servers/:server_id/profile", MemberController, :update_my_profile
    get "/servers/:server_id/messages/search", MessageController, :search

    post "/servers/:server_id/channels", ChannelController, :create
    patch "/channels/:channel_id", ChannelController, :update
    delete "/channels/:channel_id", ChannelController, :delete

    get "/servers/:server_id/roles", RoleController, :index
    post "/servers/:server_id/roles", RoleController, :create
    patch "/servers/:server_id/members/:user_id/role", MemberController, :assign_role
    delete "/servers/:server_id/members/:user_id", MemberController, :kick

    get "/channels/:channel_id/messages", MessageController, :index
    get "/channels/:channel_id/pins", MessageController, :pins
    get "/channels/:channel_id/messages/:message_id/thread", MessageController, :thread
    post "/channels/:channel_id/messages", MessageController, :create
    patch "/channels/:channel_id/messages/:message_id", MessageController, :update
    post "/channels/:channel_id/messages/:message_id/pin", MessageController, :toggle_pin
    post "/channels/:channel_id/messages/:message_id/vote", MessageController, :vote
    post "/channels/:channel_id/messages/:message_id/reactions", MessageController, :toggle_reaction
    delete "/channels/:channel_id/messages/:message_id", MessageController, :delete

    post "/channels/:channel_id/voice/token", VoiceController, :issue_token
    post "/voice/nettest", VoiceController, :issue_nettest_token

    get "/dms", DmController, :index
    post "/dms", DmController, :open
    get "/dms/:thread_id/messages", DmController, :messages
    get "/dms/:thread_id/pins", DmController, :pins
    post "/dms/:thread_id/messages", DmController, :create_message
    patch "/dms/:thread_id/messages/:message_id", DmController, :update_message
    delete "/dms/:thread_id/messages/:message_id", DmController, :delete_message
    post "/dms/:thread_id/messages/:message_id/pin", DmController, :toggle_pin
    post "/dms/:thread_id/messages/:message_id/vote", DmController, :vote
    post "/dms/:thread_id/messages/:message_id/reactions", DmController, :toggle_reaction
    post "/dms/:thread_id/voice/token", VoiceController, :issue_dm_token
  end

  scope "/internal", VoxGuildWeb do
    pipe_through [:api, :internal]

    post "/voice/events", VoiceController, :sfu_event
  end
end
